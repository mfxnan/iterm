import Foundation
import AppCore
import FileSystem
import PackageManager
import SettingsManager

/// Execution result from a shell command.
public struct CommandResult: Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
    public let clearScreen: Bool

    public init(exitCode: Int32 = 0, stdout: String = "", stderr: String = "", clearScreen: Bool = false) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.clearScreen = clearScreen
    }

    public static let success = CommandResult(exitCode: 0)
}

/// Mutable session context passed into command execution.
public final class CommandContext: @unchecked Sendable {
    public var currentDirectory: URL
    public var previousDirectory: URL
    public var environment: [String: String]
    public var history: [String]
    public var processes: [ProcessInfoRecord]
    public let fileSystem: SandboxFileSystem
    public let packageManager: PackageManager
    public let settings: SettingsManager
    public let cancellationToken: CancellationToken
    public var onClearHistory: (@Sendable () -> Void)?
    public var onOpenEditor: (@Sendable (URL) -> Void)?
    public var onKillProcess: (@Sendable (Int32) -> Bool)?

    public init(
        currentDirectory: URL,
        previousDirectory: URL? = nil,
        environment: [String: String],
        history: [String] = [],
        processes: [ProcessInfoRecord] = [],
        fileSystem: SandboxFileSystem = .shared,
        packageManager: PackageManager = .shared,
        settings: SettingsManager = .shared,
        cancellationToken: CancellationToken = CancellationToken()
    ) {
        self.currentDirectory = currentDirectory
        self.previousDirectory = previousDirectory ?? currentDirectory
        self.environment = environment
        self.history = history
        self.processes = processes
        self.fileSystem = fileSystem
        self.packageManager = packageManager
        self.settings = settings
        self.cancellationToken = cancellationToken
    }
}

/// Protocol implemented by all built-in and package-backed iTerm commands.
public protocol TerminalCommand: Sendable {
    var name: String { get }
    var summary: String { get }
    var usage: String { get }
    func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult
}
