import Foundation
import Combine
import AppCore
import FileSystem
import TerminalEngine
import SettingsManager
import PackageManager
import CommandRegistry

/// Represents a single iTerm terminal tab/session.
@MainActor
public final class TerminalSession: Identifiable, ObservableObject {
    public let id: UUID
    @Published public var title: String
    public let engine: TerminalEngine
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        engine: TerminalEngine,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.engine = engine
        self.createdAt = createdAt
    }
}

/// Manages multiple concurrent iTerm terminal sessions/tabs.
@MainActor
public final class SessionManager: ObservableObject {
    public static let shared = SessionManager()

    @Published public private(set) var sessions: [TerminalSession] = []
    @Published public var activeSessionID: UUID?
    @Published public var editorFileURL: URL?

    private let fileSystem: SandboxFileSystem
    private let registry: CommandRegistry
    private let packageManager: PackageManager
    private let settings: SettingsManager
    private var sessionCounter = 0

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
        createSession()
    }

    public var activeSession: TerminalSession? {
        if let activeSessionID, let match = sessions.first(where: { $0.id == activeSessionID }) {
            return match
        }
        return sessions.first
    }

    @discardableResult
    public func createSession(title: String? = nil) -> TerminalSession {
        sessionCounter += 1
        let engine = TerminalEngine(
            fileSystem: fileSystem,
            registry: registry,
            packageManager: packageManager,
            settings: settings
        )
        engine.onOpenEditor = { [weak self] url in
            Task { @MainActor in
                self?.editorFileURL = url
            }
        }
        let session = TerminalSession(
            title: title ?? "zsh \(sessionCounter)",
            engine: engine
        )
        sessions.append(session)
        activeSessionID = session.id
        return session
    }

    public func closeSession(id: UUID) {
        guard sessions.count > 1 else {
            sessions.first?.engine.clear()
            return
        }
        if let idx = sessions.firstIndex(where: { $0.id == id }) {
            sessions.remove(at: idx)
            if activeSessionID == id {
                let nextIdx = min(idx, sessions.count - 1)
                activeSessionID = sessions[nextIdx].id
            }
        }
    }

    public func selectSession(id: UUID) {
        if sessions.contains(where: { $0.id == id }) {
            activeSessionID = id
        }
    }
}
