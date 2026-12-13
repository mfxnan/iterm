import Foundation
import Combine
import AppCore
import FileSystem

public enum PackageCategory: String, CaseIterable, Codable, Sendable {
    case runtime = "Runtime"
    case networking = "Networking"
    case vcs = "Version Control"
    case database = "Database"
    case editor = "Editor"
}

/// Describes an installable iOS-compatible package in iTerm.
public struct PackageDescriptor: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let description: String
    public let category: PackageCategory
    public let binaries: [String]
    public let dependencies: [String]
    public let sizeKB: Int
    public let iosImplementationNote: String

    public init(
        id: String,
        name: String,
        version: String,
        description: String,
        category: PackageCategory,
        binaries: [String],
        dependencies: [String] = [],
        sizeKB: Int,
        iosImplementationNote: String
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.description = description
        self.category = category
        self.binaries = binaries
        self.dependencies = dependencies
        self.sizeKB = sizeKB
        self.iosImplementationNote = iosImplementationNote
    }
}

public struct InstalledPackageRecord: Codable, Equatable, Sendable {
    public let id: String
    public let version: String
    public let installedAt: Date
}

/// Termux-inspired modular package manager for iTerm.
public final class PackageManager: ObservableObject, @unchecked Sendable {
    public static let shared = PackageManager()

    @Published public private(set) var catalog: [PackageDescriptor]
    @Published public private(set) var installed: [String: InstalledPackageRecord] = [:]
    @Published public private(set) var lastUpdatedAt: Date?

    private let fileSystem: SandboxFileSystem
    private let stateURL: URL
    private let lock = NSLock()

    public init(fileSystem: SandboxFileSystem = .shared) {
        self.fileSystem = fileSystem
        self.stateURL = fileSystem.prefixURL.appendingPathComponent("var/lib/pkg/installed.json")
        self.catalog = Self.defaultCatalog
        loadState()
    }

    public static let defaultCatalog: [PackageDescriptor] = [
        PackageDescriptor(
            id: "python3",
            name: "Python 3",
            version: "3.12.2-ios1",
            description: "Python 3 interpreter & scripting runtime for iOS sandbox",
            category: .runtime,
            binaries: ["python3", "python"],
            sizeKB: 14200,
            iosImplementationNote: "Runs built-in Python-compatible script/REPL engine; supports linking Python.xcframework for full CPython stdlib."
        ),
        PackageDescriptor(
            id: "nodejs",
            name: "Node.js",
            version: "22.4.0-jsc",
            description: "JavaScript runtime powered by Apple JavaScriptCore",
            category: .runtime,
            binaries: ["node", "js"],
            sizeKB: 8400,
            iosImplementationNote: "Executes real JavaScript natively on iOS via Apple JavaScriptCore with console, process, and fs bridge."
        ),
        PackageDescriptor(
            id: "git",
            name: "Git",
            version: "2.45.0-swift",
            description: "Distributed version control system (init, status, add, commit, log, branch)",
            category: .vcs,
            binaries: ["git"],
            dependencies: ["curl"],
            sizeKB: 6100,
            iosImplementationNote: "Pure-Swift Git engine operating directly on the iTerm sandbox filesystem."
        ),
        PackageDescriptor(
            id: "openssh",
            name: "OpenSSH",
            version: "9.7p1-ios",
            description: "SSH key management & remote shell utilities",
            category: .networking,
            binaries: ["ssh", "ssh-keygen", "scp"],
            sizeKB: 3800,
            iosImplementationNote: "Provides local ssh-keygen & ~/.ssh/config management; remote TCP/SSH requires Network.framework entitlements."
        ),
        PackageDescriptor(
            id: "curl",
            name: "cURL",
            version: "8.8.0-ios",
            description: "Command line tool for transferring data with URLs (HTTP/HTTPS)",
            category: .networking,
            binaries: ["curl"],
            sizeKB: 1950,
            iosImplementationNote: "Backed by native iOS URLSession with full TLS, headers, methods (-X), and output (-o) support."
        ),
        PackageDescriptor(
            id: "wget",
            name: "Wget",
            version: "1.24.5-ios",
            description: "Non-interactive network file downloader",
            category: .networking,
            binaries: ["wget"],
            sizeKB: 1650,
            iosImplementationNote: "Backed by native iOS URLSession saving downloaded files directly to your sandbox."
        ),
        PackageDescriptor(
            id: "sqlite",
            name: "SQLite",
            version: "3.46.0-ios",
            description: "Self-contained SQL database engine",
            category: .database,
            binaries: ["sqlite3"],
            sizeKB: 2100,
            iosImplementationNote: "Powered directly by iOS system libsqlite3 C library for real .db files."
        ),
        PackageDescriptor(
            id: "vim",
            name: "Vim",
            version: "9.1.0-ios",
            description: "Vi IMproved programmer's text editor",
            category: .editor,
            binaries: ["vim", "vi"],
            sizeKB: 3200,
            iosImplementationNote: "Opens integrated iTerm editor or non-interactive Ex mode in sandbox."
        ),
        PackageDescriptor(
            id: "nano",
            name: "Nano",
            version: "8.0-ios",
            description: "Simple, user-friendly terminal text editor",
            category: .editor,
            binaries: ["nano"],
            sizeKB: 1100,
            iosImplementationNote: "Opens integrated iTerm File Editor directly for the target sandbox file."
        )
    ]

    public func isInstalled(_ packageID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return installed[packageID.lowercased()] != nil
    }

    public func isBinaryAvailable(_ binaryName: String) -> Bool {
        let lower = binaryName.lowercased()
        lock.lock()
        let installedIDs = Set(installed.keys)
        lock.unlock()
        return catalog.contains { pkg in
            installedIDs.contains(pkg.id) && pkg.binaries.contains(lower)
        }
    }

    public func findPackage(named query: String) -> PackageDescriptor? {
        let lower = query.lowercased()
        return catalog.first {
            $0.id == lower || $0.name.lowercased() == lower || $0.binaries.contains(lower)
        }
    }

    public func search(_ query: String) -> [PackageDescriptor] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return catalog }
        return catalog.filter {
            $0.id.contains(q) ||
            $0.name.lowercased().contains(q) ||
            $0.description.lowercased().contains(q) ||
            $0.binaries.contains(where: { $0.contains(q) })
        }
    }

    public func updateIndex() -> String {
        lock.lock()
        lastUpdatedAt = Date()
        lock.unlock()
        return """
        Hit:1 https://packages.iterm.maftuh.dev/ios stable InRelease
        Reading package lists... Done
        Building dependency tree... Done
        All \(catalog.count) packages are up to date.
        """
    }

    public func upgradeAll() -> [String] {
        lock.lock()
        let ids = Array(installed.keys)
        lock.unlock()

        var updated: [String] = []
        for id in ids {
            if let pkg = findPackage(named: id), installed[id]?.version != pkg.version {
                _ = try? install(id)
                updated.append(pkg.id)
            }
        }
        return updated
    }

    @discardableResult
    public func install(_ name: String) throws -> [PackageDescriptor] {
        guard let pkg = findPackage(named: name) else {
            throw ITermError.packageNotFound(name)
        }

        var newlyInstalled: [PackageDescriptor] = []

        for dep in pkg.dependencies where !isInstalled(dep) {
            newlyInstalled.append(contentsOf: try install(dep))
        }

        let binDir = fileSystem.prefixURL.appendingPathComponent("bin", isDirectory: true)
        try fileSystem.createDirectory(at: binDir, intermediates: true)

        for binary in pkg.binaries {
            let binURL = binDir.appendingPathComponent(binary)
            let shim = "#!/usr/bin/env iterm-sh\n# iTerm package shim: \(pkg.name) \(pkg.version)\n"
            try fileSystem.writeText(shim, to: binURL)
            try fileSystem.setPermissions("755", at: binURL)
        }

        let record = InstalledPackageRecord(id: pkg.id, version: pkg.version, installedAt: Date())
        lock.lock()
        installed[pkg.id] = record
        lock.unlock()
        saveState()
        newlyInstalled.append(pkg)

        DispatchQueue.main.async {
            self.objectWillChange.send()
        }
        return newlyInstalled
    }

    public func uninstall(_ name: String) throws -> PackageDescriptor {
        guard let pkg = findPackage(named: name) else {
            throw ITermError.packageNotFound(name)
        }
        guard isInstalled(pkg.id) else {
            throw ITermError.invalidArgument("Package '\(pkg.id)' is not installed")
        }

        let binDir = fileSystem.prefixURL.appendingPathComponent("bin", isDirectory: true)
        for binary in pkg.binaries {
            let binURL = binDir.appendingPathComponent(binary)
            if fileSystem.exists(at: binURL) {
                try? fileSystem.deleteItem(at: binURL, recursive: false)
            }
        }

        lock.lock()
        installed.removeValue(forKey: pkg.id)
        lock.unlock()
        saveState()

        DispatchQueue.main.async {
            self.objectWillChange.send()
        }
        return pkg
    }

    public func listInstalled() -> [PackageDescriptor] {
        lock.lock()
        let ids = Set(installed.keys)
        lock.unlock()
        return catalog.filter { ids.contains($0.id) }
    }

    private func loadState() {
        guard let data = try? Data(contentsOf: stateURL),
              let decoded = try? JSONDecoder().decode([String: InstalledPackageRecord].self, from: data) else {
            return
        }
        installed = decoded
    }

    private func saveState() {
        let dir = stateURL.deletingLastPathComponent()
        try? fileSystem.createDirectory(at: dir, intermediates: true)
        lock.lock()
        let snapshot = installed
        lock.unlock()
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }
}
