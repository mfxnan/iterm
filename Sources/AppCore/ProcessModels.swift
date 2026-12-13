import Foundation

/// Cooperative cancellation token for running commands and foreground processes.
public final class CancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var _isCancelled = false
    private var handlers: [@Sendable () -> Void] = []

    public init() {}

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isCancelled
    }

    public func cancel() {
        lock.lock()
        if _isCancelled {
            lock.unlock()
            return
        }
        _isCancelled = true
        let currentHandlers = handlers
        handlers.removeAll()
        lock.unlock()

        for handler in currentHandlers {
            handler()
        }
    }

    public func onCancel(_ handler: @escaping @Sendable () -> Void) {
        lock.lock()
        if _isCancelled {
            lock.unlock()
            handler()
            return
        }
        handlers.append(handler)
        lock.unlock()
    }
}

/// Represents a tracked process/job inside an iTerm session.
public struct ProcessInfoRecord: Identifiable, Sendable, Equatable {
    public let pid: Int32
    public let ppid: Int32
    public let command: String
    public let startTime: Date
    public var state: ProcessState

    public var id: Int32 { pid }

    public enum ProcessState: String, Sendable, Equatable {
        case running = "R"
        case sleeping = "S"
        case stopped = "T"
        case terminated = "Z"
    }

    public init(
        pid: Int32,
        ppid: Int32 = 1,
        command: String,
        startTime: Date = Date(),
        state: ProcessState = .running
    ) {
        self.pid = pid
        self.ppid = ppid
        self.command = command
        self.startTime = startTime
        self.state = state
    }
}
