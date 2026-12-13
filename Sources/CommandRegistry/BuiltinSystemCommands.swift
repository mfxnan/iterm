import Foundation
import AppCore
import FileSystem
import PackageManager

public struct EchoCommand: TerminalCommand {
    public let name = "echo"
    public let summary = "Display a line of text"
    public let usage = "echo [-n] [-e] [string...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var noNewline = false
        var interpretEscapes = false
        var items: [String] = []
        var parsingFlags = true

        for arg in args {
            if parsingFlags && arg.hasPrefix("-") && arg.count > 1 && arg.dropFirst().allSatisfy({ $0 == "n" || $0 == "e" }) {
                if arg.contains("n") { noNewline = true }
                if arg.contains("e") { interpretEscapes = true }
            } else {
                parsingFlags = false
                items.append(arg)
            }
        }

        var text = items.joined(separator: " ")
        if interpretEscapes {
            text = text
                .replacingOccurrences(of: "\\n", with: "\n")
                .replacingOccurrences(of: "\\t", with: "\t")
                .replacingOccurrences(of: "\\r", with: "\r")
                .replacingOccurrences(of: "\\e", with: "\u{001B}")
                .replacingOccurrences(of: "\\033", with: "\u{001B}")
                .replacingOccurrences(of: "\\x1b", with: "\u{001B}")
        }
        return CommandResult(stdout: noNewline ? text : text + "\n")
    }
}

public struct WhoamiCommand: TerminalCommand {
    public let name = "whoami"
    public let summary = "Print effective user name"
    public let usage = "whoami"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let user = context.environment["USER"] ?? AppIdentity.defaultUser
        return CommandResult(stdout: "\(user)\n")
    }
}

public struct UnameCommand: TerminalCommand {
    public let name = "uname"
    public let summary = "Print system information"
    public let usage = "uname [-a] [-s] [-n] [-r] [-m]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let sysname = "Darwin"
        let nodename = context.environment["HOSTNAME"] ?? AppIdentity.defaultHost
        let osVersion = ProcessInfo.processInfo.operatingSystemVersionString
        let release = "iOS-\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).\(ProcessInfo.processInfo.operatingSystemVersion.minorVersion)"
        #if arch(arm64)
        let machine = "arm64"
        #elseif arch(x86_64)
        let machine = "x86_64"
        #else
        let machine = "arm64"
        #endif

        if args.isEmpty || args.contains("-s") {
            return CommandResult(stdout: "\(sysname)\n")
        }
        if args.contains("-a") {
            return CommandResult(stdout: "\(sysname) \(nodename) \(release) \(osVersion) \(machine)\n")
        }
        var parts: [String] = []
        if args.contains("-n") { parts.append(nodename) }
        if args.contains("-r") { parts.append(release) }
        if args.contains("-m") { parts.append(machine) }
        return CommandResult(stdout: (parts.isEmpty ? [sysname] : parts).joined(separator: " ") + "\n")
    }
}

public struct PsCommand: TerminalCommand {
    public let name = "ps"
    public let summary = "Report a snapshot of current session processes"
    public let usage = "ps"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm:ss"

        var out = "  PID  PPID STAT START     COMMAND\n"
        out += String(format: "%5d %5d %-4@ %-9@ %@\n", 1, 0, "S" as NSString, "00:00:00" as NSString, context.settings.defaultShell.rawValue)

        for proc in context.processes {
            let start = fmt.string(from: proc.startTime)
            out += String(
                format: "%5d %5d %-4@ %-9@ %@\n",
                proc.pid,
                proc.ppid,
                proc.state.rawValue as NSString,
                start as NSString,
                proc.command
            )
        }
        return CommandResult(stdout: out)
    }
}

public struct KillCommand: TerminalCommand {
    public let name = "kill"
    public let summary = "Terminate a session process by PID"
    public let usage = "kill [-9] pid"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let filtered = args.filter { !$0.hasPrefix("-") }
        guard let pidStr = filtered.first, let pid = Int32(pidStr) else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        if context.onKillProcess?(pid) == true {
            return CommandResult(stdout: "Terminated process \(pid)\n")
        }
        return CommandResult(exitCode: 1, stderr: "kill: (\(pid)) - No such process\n")
    }
}

public struct ClearCommand: TerminalCommand {
    public let name = "clear"
    public let summary = "Clear the terminal screen"
    public let usage = "clear"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        CommandResult(exitCode: 0, stdout: "", stderr: "", clearScreen: true)
    }
}

public struct HistoryCommand: TerminalCommand {
    public let name = "history"
    public let summary = "Display or clear command history"
    public let usage = "history [-c]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        if args.contains("-c") {
            context.history.removeAll()
            context.onClearHistory?()
            return .success
        }
        var out = ""
        for (idx, cmd) in context.history.enumerated() {
            out += String(format: "%5d  %@\n", idx + 1, cmd)
        }
        return CommandResult(stdout: out)
    }
}

public struct EnvCommand: TerminalCommand {
    public let name = "env"
    public let summary = "Display environment variables"
    public let usage = "env"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let sorted = context.environment.sorted { $0.key < $1.key }
        let out = sorted.map { "\($0.key)=\($0.value)" }.joined(separator: "\n") + "\n"
        return CommandResult(stdout: out)
    }
}

public struct ExportCommand: TerminalCommand {
    public let name = "export"
    public let summary = "Set environment variables"
    public let usage = "export NAME=VALUE [NAME2=VALUE2...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        if args.isEmpty {
            let sorted = context.environment.sorted { $0.key < $1.key }
            let out = sorted.map { "declare -x \($0.key)=\"\($0.value)\"" }.joined(separator: "\n") + "\n"
            return CommandResult(stdout: out)
        }
        for arg in args {
            if let eq = arg.firstIndex(of: "=") {
                let key = String(arg[..<eq])
                let val = String(arg[arg.index(after: eq)...])
                context.environment[key] = val
            } else {
                context.environment[arg] = context.environment[arg] ?? ""
            }
        }
        return .success
    }
}

public struct WhichCommand: TerminalCommand {
    public let name = "which"
    public let summary = "Locate a command in iTerm"
    public let usage = "which command..."

    private let builtInNames: Set<String>

    public init(builtInNames: Set<String>) {
        self.builtInNames = builtInNames
    }

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard !args.isEmpty else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        var out = ""
        var err = ""
        var code: Int32 = 0

        for cmd in args {
            let binURL = context.fileSystem.prefixURL.appendingPathComponent("bin/\(cmd)")
            if context.packageManager.isBinaryAvailable(cmd) || context.fileSystem.exists(at: binURL) {
                out += "/usr/bin/\(cmd)\n"
            } else if builtInNames.contains(cmd) {
                out += "\(cmd): iTerm shell built-in\n"
            } else {
                err += "\(cmd) not found\n"
                code = 1
            }
        }
        return CommandResult(exitCode: code, stdout: out, stderr: err)
    }
}

public struct HelpCommand: TerminalCommand {
    public let name = "help"
    public let summary = "Show available commands and shortcuts"
    public let usage = "help [command]"

    private let commandsProvider: @Sendable () -> [TerminalCommand]

    public init(commandsProvider: @escaping @Sendable () -> [TerminalCommand]) {
        self.commandsProvider = commandsProvider
    }

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let all = commandsProvider().sorted { $0.name < $1.name }

        if let query = args.first {
            if let match = all.first(where: { $0.name == query }) {
                return CommandResult(stdout: """
                \u{001B}[1;36m\(match.name)\u{001B}[0m — \(match.summary)
                Usage: \(match.usage)

                """)
            }
            return CommandResult(exitCode: 1, stderr: "help: no help topics match '\(query)'\n")
        }

        var out = "\u{001B}[1;32miTerm \(AppIdentity.version)\u{001B}[0m — \(AppIdentity.tagline)\n\n"
        out += "\u{001B}[1;33mBuilt-in Commands:\u{001B}[0m\n"
        for cmd in all {
            let padded = cmd.name.padding(toLength: 14, withPad: " ", startingAt: 0)
            out += "  \u{001B}[36m\(padded)\u{001B}[0m \(cmd.summary)\n"
        }
        out += "\n\u{001B}[1;33mShortcuts:\u{001B}[0m\n"
        out += "  CTRL+C  Interrupt running command\n"
        out += "  CTRL+D  End of input / close session\n"
        out += "  CTRL+L  Clear terminal screen\n"
        out += "  TAB     Auto-complete command or path\n"
        return CommandResult(stdout: out)
    }
}

public struct HeadCommand: TerminalCommand {
    public let name = "head"
    public let summary = "Output the first part of files"
    public let usage = "head [-n count] [file...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var count = 10
        var files: [String] = []
        var i = 0
        while i < args.count {
            if args[i] == "-n", i + 1 < args.count, let n = Int(args[i + 1]) {
                count = max(0, n)
                i += 2
            } else {
                files.append(args[i])
                i += 1
            }
        }
        let content: String
        if let file = files.first {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            content = try context.fileSystem.readText(at: url)
        } else {
            content = stdin
        }
        let lines = content.components(separatedBy: "\n").prefix(count)
        return CommandResult(stdout: lines.joined(separator: "\n") + (lines.isEmpty ? "" : "\n"))
    }
}

public struct TailCommand: TerminalCommand {
    public let name = "tail"
    public let summary = "Output the last part of files"
    public let usage = "tail [-n count] [file...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var count = 10
        var files: [String] = []
        var i = 0
        while i < args.count {
            if args[i] == "-n", i + 1 < args.count, let n = Int(args[i + 1]) {
                count = max(0, n)
                i += 2
            } else {
                files.append(args[i])
                i += 1
            }
        }
        let content: String
        if let file = files.first {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            content = try context.fileSystem.readText(at: url)
        } else {
            content = stdin
        }
        var lines = content.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        let slice = lines.suffix(count)
        return CommandResult(stdout: slice.joined(separator: "\n") + (slice.isEmpty ? "" : "\n"))
    }
}

public struct WcCommand: TerminalCommand {
    public let name = "wc"
    public let summary = "Print newline, word, and byte counts"
    public let usage = "wc [-l] [-w] [-c] [file...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let files = args.filter { !$0.hasPrefix("-") }
        let showLines = args.contains("-l") || (!args.contains("-w") && !args.contains("-c"))
        let showWords = args.contains("-w") || (!args.contains("-l") && !args.contains("-c"))
        let showBytes = args.contains("-c") || (!args.contains("-l") && !args.contains("-w"))

        func formatCounts(_ text: String, label: String?) -> String {
            let lineCount = text.filter { $0 == "\n" }.count
            let wordCount = text.split { $0.isWhitespace }.count
            let byteCount = text.utf8.count
            var parts: [String] = []
            if showLines { parts.append(String(format: "%7d", lineCount)) }
            if showWords { parts.append(String(format: "%7d", wordCount)) }
            if showBytes { parts.append(String(format: "%7d", byteCount)) }
            if let label { parts.append(" \(label)") }
            return parts.joined() + "\n"
        }

        if files.isEmpty {
            return CommandResult(stdout: formatCounts(stdin, label: nil))
        }
        var out = ""
        for file in files {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            let text = try context.fileSystem.readText(at: url)
            out += formatCounts(text, label: file)
        }
        return CommandResult(stdout: out)
    }
}

public struct DateCommand: TerminalCommand {
    public let name = "date"
    public let summary = "Display current date and time"
    public let usage = "date"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE MMM dd HH:mm:ss zzz yyyy"
        return CommandResult(stdout: fmt.string(from: Date()) + "\n")
    }
}

public struct SleepCommand: TerminalCommand {
    public let name = "sleep"
    public let summary = "Suspend execution for an interval of time"
    public let usage = "sleep seconds"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard let raw = args.first, let seconds = Double(raw), seconds >= 0 else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        let step: UInt64 = 100_000_000 // 0.1s polling for Ctrl+C responsiveness
        var remaining = UInt64(seconds * 1_000_000_000)
        while remaining > 0 {
            if context.cancellationToken.isCancelled {
                throw ITermError.cancelled
            }
            let chunk = min(remaining, step)
            try await Task.sleep(nanoseconds: chunk)
            remaining -= chunk
        }
        return .success
    }
}

public struct TreeCommand: TerminalCommand {
    public let name = "tree"
    public let summary = "List contents of directories in a tree-like format"
    public let usage = "tree [path]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let target = args.first ?? "."
        let rootURL = context.fileSystem.resolveURL(target, currentDirectory: context.currentDirectory)
        guard context.fileSystem.exists(at: rootURL) else {
            return CommandResult(exitCode: 1, stderr: "tree: \(target): No such file or directory\n")
        }

        var out = "\u{001B}[1;34m\(target)\u{001B}[0m\n"
        var dirs = 0
        var files = 0

        func walk(_ url: URL, prefix: String) {
            guard let entries = try? context.fileSystem.listDirectory(at: url, includeHidden: false) else { return }
            for (idx, entry) in entries.enumerated() {
                let isLast = idx == entries.count - 1
                let connector = isLast ? "└── " : "├── "
                let name = entry.isDirectory ? "\u{001B}[1;34m\(entry.name)\u{001B}[0m" : entry.name
                out += "\(prefix)\(connector)\(name)\n"
                if entry.isDirectory {
                    dirs += 1
                    walk(entry.url, prefix: prefix + (isLast ? "    " : "│   "))
                } else {
                    files += 1
                }
            }
        }

        walk(rootURL, prefix: "")
        out += "\n\(dirs) directories, \(files) files\n"
        return CommandResult(stdout: out)
    }
}

public struct TrueCommand: TerminalCommand {
    public let name = "true"
    public let summary = "Return a successful exit status"
    public let usage = "true"
    public init() {}
    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult { .success }
}

public struct FalseCommand: TerminalCommand {
    public let name = "false"
    public let summary = "Return an unsuccessful exit status"
    public let usage = "false"
    public init() {}
    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        CommandResult(exitCode: 1)
    }
}
