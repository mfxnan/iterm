import Foundation
import Combine
import AppCore
import FileSystem
import ShellInterpreter
import CommandRegistry
import PackageManager
import SettingsManager

/// Core terminal execution engine for a single terminal session.
@MainActor
public final class TerminalEngine: ObservableObject {
    @Published public private(set) var lines: [TerminalLine] = []
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var currentDirectory: URL
    @Published public private(set) var lastExitCode: Int32 = 0
    @Published public var commandInput: String = ""

    public private(set) var environment: [String: String]
    public private(set) var history: [String]
    public private(set) var processes: [ProcessInfoRecord] = []

    private var previousDirectory: URL
    private var historyIndex: Int?
    private var nextPID: Int32 = 100
    private var activeToken: CancellationToken?
    private var activeTask: Task<Void, Never>?

    private let ansiParser = ANSIParser()
    private let fileSystem: SandboxFileSystem
    private let registry: CommandRegistry
    private let packageManager: PackageManager
    private let settings: SettingsManager

    public var onOpenEditor: (@Sendable (URL) -> Void)?

    public init(
        fileSystem: SandboxFileSystem = .shared,
        registry: CommandRegistry = .shared,
        packageManager: PackageManager = .shared,
        settings: SettingsManager = .shared
    ) {
        self.fileSystem = fileSystem
        self.registry = registry
        self.packageManager = packageManager
        self.settings = settings
        self.currentDirectory = fileSystem.homeURL
        self.previousDirectory = fileSystem.homeURL
        self.history = settings.loadPersistedHistory()

        self.environment = [
            "USER": AppIdentity.defaultUser,
            "HOSTNAME": AppIdentity.defaultHost,
            "HOME": fileSystem.homeURL.path,
            "PREFIX": fileSystem.prefixURL.path,
            "TMPDIR": fileSystem.tmpURL.path,
            "PWD": "~",
            "PATH": "\(fileSystem.prefixURL.path)/bin:/usr/bin:/bin",
            "SHELL": "/bin/\(settings.defaultShell.rawValue)",
            "TERM": "xterm-256color",
            "LANG": "en_US.UTF-8",
            "?": "0"
        ]

        appendWelcomeBanner()
    }

    public var promptDisplayPath: String {
        fileSystem.displayPath(for: currentDirectory)
    }

    public var promptUserHost: String {
        let user = environment["USER"] ?? AppIdentity.defaultUser
        let host = environment["HOSTNAME"] ?? AppIdentity.defaultHost
        return "\(user)@\(host)"
    }

    public func appendWelcomeBanner() {
        appendANSI("""
        \u{001B}[1;32miTerm\u{001B}[0m \u{001B}[2mv\(AppIdentity.version)\u{001B}[0m — \(AppIdentity.tagline)
        \u{001B}[2mType 'help' for commands or 'pkg search' for packages.\u{001B}[0m

        """)
    }

    public func clear() {
        lines.removeAll()
        ansiParser.reset()
    }

    public func interrupt() {
        guard isRunning else {
            appendANSI("^C\n")
            commandInput = ""
            return
        }
        activeToken?.cancel()
        activeTask?.cancel()
        appendANSI("\u{001B}[31m^C\u{001B}[0m\n")
        isRunning = false
    }

    public func handleEOF() {
        if commandInput.isEmpty && !isRunning {
            appendANSI("logout\n")
        }
    }

    public func navigateHistory(up: Bool) {
        guard !history.isEmpty else { return }
        if up {
            if let idx = historyIndex {
                historyIndex = max(0, idx - 1)
            } else {
                historyIndex = history.count - 1
            }
            commandInput = history[historyIndex!]
        } else {
            guard let idx = historyIndex else { return }
            if idx + 1 < history.count {
                historyIndex = idx + 1
                commandInput = history[idx + 1]
            } else {
                historyIndex = nil
                commandInput = ""
            }
        }
    }

    /// Tab auto-completion for commands and sandbox file paths.
    public func autoComplete() {
        let trimmed = commandInput
        let parts = trimmed.split(separator: " ", omittingEmptySubsequences: false).map(String.init)

        if parts.count <= 1 {
            let prefix = parts.first ?? ""
            let matches = registry.allCommandNames().filter { $0.hasPrefix(prefix) }
            if matches.count == 1 {
                commandInput = matches[0] + " "
            } else if matches.count > 1 {
                appendANSI("\n" + matches.joined(separator: "  ") + "\n")
            }
            return
        }

        let lastArg = parts.last ?? ""
        let nsArg = lastArg as NSString
        let dirPart = nsArg.deletingLastPathComponent
        let filePrefix = nsArg.lastPathComponent

        let searchDir = dirPart.isEmpty
            ? currentDirectory
            : fileSystem.resolveURL(dirPart, currentDirectory: currentDirectory)

        guard let entries = try? fileSystem.listDirectory(at: searchDir, includeHidden: filePrefix.hasPrefix(".")) else {
            return
        }

        let matches = entries.filter { $0.name.hasPrefix(filePrefix) }
        if matches.count == 1, let only = matches.first {
            let completedName = only.isDirectory ? only.name + "/" : only.name + " "
            let fullCompleted = dirPart.isEmpty ? completedName : (dirPart as NSString).appendingPathComponent(completedName)
            var updatedParts = parts
            updatedParts[updatedParts.count - 1] = fullCompleted
            commandInput = updatedParts.joined(separator: " ")
        } else if matches.count > 1 {
            let names = matches.map { $0.isDirectory ? "\($0.name)/" : $0.name }
            appendANSI("\n" + names.joined(separator: "  ") + "\n")
        }
    }

    public func submitCurrentCommand() {
        let raw = commandInput
        commandInput = ""
        historyIndex = nil
        execute(raw)
    }

    public func execute(_ rawCommand: String) {
        let trimmed = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)

        // Echo prompt + command to scrollback
        let promptLine = "\u{001B}[1;32m\(promptUserHost)\u{001B}[0m:\u{001B}[1;36m\(promptDisplayPath)\u{001B}[0m$ \(rawCommand)\n"
        appendANSI(promptLine)

        guard !trimmed.isEmpty else { return }

        if history.last != trimmed {
            history.append(trimmed)
            if history.count > settings.historyLimit {
                history.removeFirst(history.count - settings.historyLimit)
            }
            settings.savePersistedHistory(history)
        }

        let token = CancellationToken()
        activeToken = token
        isRunning = true

        let pid = nextPID
        nextPID += 1
        let proc = ProcessInfoRecord(pid: pid, command: trimmed, state: .running)
        processes.append(proc)

        activeTask = Task { [weak self] in
            guard let self else { return }
            await self.runParsedCommand(trimmed, pid: pid, token: token)
        }
    }

    private func runParsedCommand(_ input: String, pid: Int32, token: CancellationToken) async {
        defer {
            if let idx = processes.firstIndex(where: { $0.pid == pid }) {
                processes.remove(at: idx)
            }
            isRunning = false
            activeToken = nil
            activeTask = nil
        }

        let context = CommandContext(
            currentDirectory: currentDirectory,
            previousDirectory: previousDirectory,
            environment: environment,
            history: history,
            processes: processes,
            fileSystem: fileSystem,
            packageManager: packageManager,
            settings: settings,
            cancellationToken: token
        )
        context.onClearHistory = { [weak self] in
            Task { @MainActor in
                self?.history.removeAll()
                self?.settings.clearPersistedHistory()
            }
        }
        context.onOpenEditor = onOpenEditor
        context.onKillProcess = { [weak self] targetPID in
            guard self != nil else { return false }
            if targetPID == pid {
                token.cancel()
                return true
            }
            return false
        }

        do {
            let chain = try ShellParser.parse(
                input,
                environment: context.environment,
                fileSystem: fileSystem,
                currentDirectory: context.currentDirectory
            )

            var lastCode: Int32 = 0
            for item in chain {
                if token.isCancelled { break }

                let pipelineResult = try await executePipeline(item.pipeline, context: context)
                lastCode = pipelineResult.exitCode
                context.environment["?"] = "\(lastCode)"

                if pipelineResult.clearScreen {
                    clear()
                }
                if !pipelineResult.stdout.isEmpty {
                    appendANSI(pipelineResult.stdout)
                }
                if !pipelineResult.stderr.isEmpty {
                    appendANSI("\u{001B}[31m\(pipelineResult.stderr)\u{001B}[0m")
                }

                if let op = item.nextOperator {
                    if op == .and && lastCode != 0 { break }
                    if op == .or && lastCode == 0 { break }
                }
            }

            currentDirectory = context.currentDirectory
            previousDirectory = context.previousDirectory
            environment = context.environment
            lastExitCode = lastCode
        } catch let err as ITermError {
            if case .cancelled = err {
                lastExitCode = 130
            } else {
                appendANSI("\u{001B}[31m\(err.localizedDescription)\u{001B}[0m\n")
                lastExitCode = 1
            }
            environment["?"] = "\(lastExitCode)"
        } catch {
            appendANSI("\u{001B}[31m\(error.localizedDescription)\u{001B}[0m\n")
            lastExitCode = 1
            environment["?"] = "1"
        }
    }

    private func executePipeline(_ pipeline: Pipeline, context: CommandContext) async throws -> CommandResult {
        var pipeInput = ""
        var finalResult = CommandResult.success

        for (index, parsed) in pipeline.commands.enumerated() {
            if context.cancellationToken.isCancelled {
                throw ITermError.cancelled
            }

            if parsed.name == "__assign" {
                for (k, v) in parsed.assignments {
                    context.environment[k] = v
                }
                finalResult = .success
                continue
            }

            // Apply stdin redirection if present
            var cmdStdin = pipeInput
            for redir in parsed.redirections where redir.type == .stdin {
                let url = fileSystem.resolveURL(redir.target, currentDirectory: context.currentDirectory)
                cmdStdin = try fileSystem.readText(at: url)
            }

            guard let cmd = registry.command(named: parsed.name) else {
                return CommandResult(
                    exitCode: 127,
                    stderr: "iterm: \(parsed.name): command not found\n"
                )
            }

            // Temporarily apply inline env assignments
            var savedEnv: [String: String?] = [:]
            for (k, v) in parsed.assignments {
                savedEnv[k] = context.environment[k]
                context.environment[k] = v
            }
            defer {
                for (k, oldVal) in savedEnv {
                    if let oldVal { context.environment[k] = oldVal } else { context.environment.removeValue(forKey: k) }
                }
            }

            var result = try await cmd.execute(args: parsed.arguments, stdin: cmdStdin, context: context)

            // Handle stdout redirections (> and >>)
            let outRedirs = parsed.redirections.filter { $0.type == .stdoutOverwrite || $0.type == .stdoutAppend }
            if !outRedirs.isEmpty {
                for redir in outRedirs {
                    let url = fileSystem.resolveURL(redir.target, currentDirectory: context.currentDirectory)
                    try fileSystem.writeText(result.stdout, to: url, append: redir.type == .stdoutAppend)
                }
                result = CommandResult(exitCode: result.exitCode, stdout: "", stderr: result.stderr, clearScreen: result.clearScreen)
            }

            let isLast = index == pipeline.commands.count - 1
            if isLast {
                finalResult = result
            } else {
                pipeInput = result.stdout
                if !result.stderr.isEmpty {
                    appendANSI("\u{001B}[31m\(result.stderr)\u{001B}[0m")
                }
            }
        }

        return finalResult
    }

    public func appendANSI(_ text: String) {
        let parsed = ansiParser.parse(text)
        if parsed.shouldClear {
            lines.removeAll()
        }
        lines.append(contentsOf: parsed.lines)
        let limit = settings.scrollbackLimit
        if lines.count > limit {
            lines.removeFirst(lines.count - limit)
        }
    }

    public func copyAllOutput() -> String {
        lines.map(\.plainText).joined(separator: "\n")
    }
}
