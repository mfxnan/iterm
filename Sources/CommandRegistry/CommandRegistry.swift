import Foundation
import AppCore

/// Central registry for all built-in and package-backed commands in iTerm.
public final class CommandRegistry: @unchecked Sendable {
    public static let shared = CommandRegistry()

    private var commands: [String: TerminalCommand] = [:]
    private let lock = NSLock()

    public init() {
        registerDefaults()
    }

    public func register(_ command: TerminalCommand) {
        lock.lock()
        commands[command.name] = command
        lock.unlock()
    }

    public func command(named name: String) -> TerminalCommand? {
        lock.lock()
        defer { lock.unlock() }
        return commands[name]
    }

    public func allCommands() -> [TerminalCommand] {
        lock.lock()
        defer { lock.unlock() }
        return Array(commands.values)
    }

    public func allCommandNames() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return Array(commands.keys).sorted()
    }

    private func registerDefaults() {
        let builtins: [TerminalCommand] = [
            // Core filesystem & text commands
            LsCommand(),
            CdCommand(),
            PwdCommand(),
            MkdirCommand(),
            TouchCommand(),
            RmCommand(),
            CpCommand(),
            MvCommand(),
            CatCommand(),
            ChmodCommand(),
            GrepCommand(),
            FindCommand(),
            HeadCommand(),
            TailCommand(),
            WcCommand(),
            TreeCommand(),

            // System, environment & shell commands
            EchoCommand(),
            WhoamiCommand(),
            UnameCommand(),
            PsCommand(),
            KillCommand(),
            ClearCommand(),
            HistoryCommand(),
            EnvCommand(),
            ExportCommand(),
            DateCommand(),
            SleepCommand(),
            TrueCommand(),
            FalseCommand(),

            // Package manager & iOS-compatible runtimes
            PkgCommand(),
            CurlCommand(),
            WgetCommand(),
            NodeCommand(),
            SqliteCommand(),
            GitCommand(),
            PythonCommand(),
            SshKeygenCommand(),
            EditorCommand(name: "nano", summary: "Open file in iTerm editor"),
            EditorCommand(name: "vim", summary: "Open file in iTerm editor"),
            EditorCommand(name: "vi", summary: "Open file in iTerm editor")
        ]

        for cmd in builtins {
            commands[cmd.name] = cmd
        }

        // Alias `js` -> `node`, `python` -> `python3`
        commands["js"] = NodeCommand()
        commands["python"] = PythonCommand()

        let names = Set(commands.keys)
        commands["which"] = WhichCommand(builtInNames: names)
        commands["help"] = HelpCommand { [weak self] in
            self?.allCommands() ?? []
        }
    }
}
