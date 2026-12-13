import Foundation

/// Application identity and global constants for iTerm.
public enum AppIdentity {
    public static let appName = "iTerm"
    public static let productName = "iTerm"
    public static let displayName = "iTerm"
    public static let bundleIdentifier = "com.maftuh.iterm"
    public static let tagline = "Your Terminal. Your iPhone."
    public static let version = "1.0.0"
    public static let build = "1"
    public static let defaultUser = "mobile"
    public static let defaultHost = "iPhone"
}

/// Top-level navigation tabs in iTerm.
public enum AppTab: String, CaseIterable, Identifiable, Sendable {
    case terminal = "Terminal"
    case files = "Files"
    case packages = "Packages"
    case settings = "Settings"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .terminal: return "terminal.fill"
        case .files: return "folder.fill"
        case .packages: return "shippingbox.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Unified error type across iTerm modules.
public enum ITermError: LocalizedError, Sendable {
    case fileNotFound(String)
    case directoryNotFound(String)
    case permissionDenied(String)
    case alreadyExists(String)
    case isDirectory(String)
    case notADirectory(String)
    case invalidArgument(String)
    case commandNotFound(String)
    case syntaxError(String)
    case executionFailed(Int32, String)
    case cancelled
    case packageNotFound(String)
    case networkError(String)
    case unsupportedOnIOS(String)
    case ioError(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "No such file or directory: \(path)"
        case .directoryNotFound(let path):
            return "Directory not found: \(path)"
        case .permissionDenied(let msg):
            return "Permission denied: \(msg)"
        case .alreadyExists(let path):
            return "File exists: \(path)"
        case .isDirectory(let path):
            return "Is a directory: \(path)"
        case .notADirectory(let path):
            return "Not a directory: \(path)"
        case .invalidArgument(let msg):
            return "Invalid argument: \(msg)"
        case .commandNotFound(let cmd):
            return "iterm: \(cmd): command not found"
        case .syntaxError(let msg):
            return "iterm: syntax error: \(msg)"
        case .executionFailed(let code, let msg):
            return msg.isEmpty ? "Process exited with status \(code)" : msg
        case .cancelled:
            return "^C"
        case .packageNotFound(let name):
            return "Unable to locate package \(name)"
        case .networkError(let msg):
            return "Network error: \(msg)"
        case .unsupportedOnIOS(let msg):
            return "iOS sandbox restriction: \(msg)"
        case .ioError(let msg):
            return "I/O error: \(msg)"
        }
    }
}
