import Foundation
import Combine
import AppCore

/// Metadata for a file or directory inside the iTerm sandbox.
public struct FileEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let isDirectory: Bool
    public let isSymlink: Bool
    public let size: Int64
    public let permissions: Int
    public let modifiedAt: Date
    public let owner: String

    public init(
        name: String,
        url: URL,
        isDirectory: Bool,
        isSymlink: Bool = false,
        size: Int64,
        permissions: Int,
        modifiedAt: Date,
        owner: String = AppIdentity.defaultUser
    ) {
        self.id = url.path
        self.name = name
        self.url = url
        self.isDirectory = isDirectory
        self.isSymlink = isSymlink
        self.size = size
        self.permissions = permissions
        self.modifiedAt = modifiedAt
        self.owner = owner
    }

    /// Unix-style permission string, e.g. `drwxr-xr-x` or `-rw-r--r--`.
    public var permissionString: String {
        let prefix = isSymlink ? "l" : (isDirectory ? "d" : "-")
        let bits = [
            (permissions >> 6) & 0b111,
            (permissions >> 3) & 0b111,
            permissions & 0b111
        ]
        let perms = bits.map { triad -> String in
            let r = (triad & 4) != 0 ? "r" : "-"
            let w = (triad & 2) != 0 ? "w" : "-"
            let x = (triad & 1) != 0 ? "x" : "-"
            return r + w + x
        }.joined()
        return prefix + perms
    }

    public var formattedSize: String {
        if size < 1024 { return "\(size)B" }
        let kb = Double(size) / 1024.0
        if kb < 1024 { return String(format: "%.1fK", kb) }
        let mb = kb / 1024.0
        if mb < 1024 { return String(format: "%.1fM", mb) }
        return String(format: "%.1fG", mb / 1024.0)
    }
}

/// Real sandboxed filesystem shared by the Terminal Engine, Package Manager, and iTerm Files UI.
public final class SandboxFileSystem: ObservableObject, @unchecked Sendable {
    public static let shared = SandboxFileSystem()

    public let rootURL: URL
    public let homeURL: URL
    public let prefixURL: URL
    public let tmpURL: URL

    public let didChange = PassthroughSubject<URL, Never>()

    private let fm = FileManager.default
    private let lock = NSLock()

    public init(rootURL: URL? = nil) {
        if let rootURL {
            self.rootURL = rootURL.standardizedFileURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.rootURL = docs.standardizedFileURL
        }
        self.homeURL = self.rootURL.appendingPathComponent("home", isDirectory: true)
        self.prefixURL = self.rootURL.appendingPathComponent("usr", isDirectory: true)
        self.tmpURL = self.rootURL.appendingPathComponent("tmp", isDirectory: true)

        bootstrapSandbox()
    }

    /// Ensures standard Unix-like directories exist inside the iOS sandbox.
    public func bootstrapSandbox() {
        let initialDirs = [
            homeURL,
            homeURL.appendingPathComponent("Projects", isDirectory: true),
            homeURL.appendingPathComponent("Documents", isDirectory: true),
            homeURL.appendingPathComponent("Downloads", isDirectory: true),
            prefixURL,
            prefixURL.appendingPathComponent("bin", isDirectory: true),
            prefixURL.appendingPathComponent("lib", isDirectory: true),
            prefixURL.appendingPathComponent("etc", isDirectory: true),
            prefixURL.appendingPathComponent("var/lib/pkg", isDirectory: true),
            tmpURL
        ]

        for dir in initialDirs {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let profileURL = homeURL.appendingPathComponent(".itermrc")
        if !fm.fileExists(atPath: profileURL.path) {
            let defaultRC = """
            # iTerm Shell Configuration
            export TERM=xterm-256color
            export LANG=en_US.UTF-8
            export EDITOR=nano
            """
            try? defaultRC.write(to: profileURL, atomically: true, encoding: .utf8)
        }

        let welcomeURL = homeURL.appendingPathComponent("README.txt")
        if !fm.fileExists(atPath: welcomeURL.path) {
            let welcome = """
            Welcome to iTerm — Your Terminal. Your iPhone.

            Sandbox Directories:
              ~           \(homeURL.path)
              $PREFIX     \(prefixURL.path)
              $TMPDIR     \(tmpURL.path)

            Try running:
              ls -la
              help
              pkg search python
              pkg install nodejs
            """
            try? welcome.write(to: welcomeURL, atomically: true, encoding: .utf8)
        }
    }

    /// Resolves a Unix-style path (relative, `~`, or `/`) into a real sandbox URL.
    public func resolveURL(_ path: String, currentDirectory: URL) -> URL {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return currentDirectory
        }

        let expanded: String
        if trimmed == "~" {
            expanded = homeURL.path
        } else if trimmed.hasPrefix("~/") {
            let suffix = String(trimmed.dropFirst(2))
            expanded = homeURL.appendingPathComponent(suffix).path
        } else if trimmed.hasPrefix("/") {
            // Map virtual POSIX paths (`/home`, `/usr`, `/tmp`, `/`) into the sandbox root
            let rootPath = rootURL.path
            if trimmed == rootPath || trimmed.hasPrefix(rootPath + "/") {
                expanded = trimmed
            } else {
                let rel = String(trimmed.dropFirst())
                expanded = rel.isEmpty ? rootPath : rootURL.appendingPathComponent(rel).path
            }
        } else {
            expanded = currentDirectory.appendingPathComponent(trimmed).path
        }

        let candidate = URL(fileURLWithPath: expanded).standardizedFileURL
        // Enforce sandbox boundary: never escape above rootURL
        let rootPath = rootURL.path
        if candidate.path == rootPath || candidate.path.hasPrefix(rootPath + "/") {
            return candidate
        }
        return rootURL
    }

    /// Returns a clean Unix-style display path (`~`, `~/Projects`, `/usr/bin`, etc.).
    public func displayPath(for url: URL) -> String {
        let path = url.standardizedFileURL.path
        let homePath = homeURL.standardizedFileURL.path
        let rootPath = rootURL.standardizedFileURL.path

        if path == homePath {
            return "~"
        }
        if path.hasPrefix(homePath + "/") {
            return "~" + String(path.dropFirst(homePath.count))
        }
        if path == rootPath {
            return "/"
        }
        if path.hasPrefix(rootPath + "/") {
            return String(path.dropFirst(rootPath.count))
        }
        return path
    }

    public func exists(at url: URL) -> Bool {
        fm.fileExists(atPath: url.path)
    }

    public func isDirectory(at url: URL) -> Bool {
        var isDir: ObjCBool = false
        return fm.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    public func entry(at url: URL) throws -> FileEntry {
        guard fm.fileExists(atPath: url.path) else {
            throw ITermError.fileNotFound(displayPath(for: url))
        }
        let attrs = try fm.attributesOfItem(atPath: url.path)
        let type = attrs[.type] as? FileAttributeType
        let isDir = type == .typeDirectory
        let isLink = type == .typeSymbolicLink
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let posix = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? (isDir ? 0o755 : 0o644)
        let mod = (attrs[.modificationDate] as? Date) ?? Date()

        return FileEntry(
            name: url.lastPathComponent,
            url: url,
            isDirectory: isDir,
            isSymlink: isLink,
            size: size,
            permissions: posix,
            modifiedAt: mod
        )
    }

    public func listDirectory(at url: URL, includeHidden: Bool = false) throws -> [FileEntry] {
        guard fm.fileExists(atPath: url.path) else {
            throw ITermError.directoryNotFound(displayPath(for: url))
        }
        guard isDirectory(at: url) else {
            throw ITermError.notADirectory(displayPath(for: url))
        }

        let items = try fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey],
            options: includeHidden ? [] : [.skipsHiddenFiles]
        )

        return try items.map { try entry(at: $0) }
            .sorted { lhs, rhs in
                if lhs.isDirectory != rhs.isDirectory {
                    return lhs.isDirectory && !rhs.isDirectory
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    public func createDirectory(at url: URL, intermediates: Bool = true) throws {
        if fm.fileExists(atPath: url.path) {
            if !intermediates {
                throw ITermError.alreadyExists(displayPath(for: url))
            }
            if !isDirectory(at: url) {
                throw ITermError.notADirectory(displayPath(for: url))
            }
            return
        }
        try fm.createDirectory(at: url, withIntermediateDirectories: intermediates)
        notifyChange(url.deletingLastPathComponent())
    }

    public func createFile(at url: URL, content: String = "") throws {
        let parent = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: parent.path) {
            throw ITermError.directoryNotFound(displayPath(for: parent))
        }
        guard let data = content.data(using: .utf8) else {
            throw ITermError.ioError("Failed to encode UTF-8 content")
        }
        try data.write(to: url, options: .atomic)
        notifyChange(parent)
    }

    public func touch(at url: URL) throws {
        if fm.fileExists(atPath: url.path) {
            try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        } else {
            try createFile(at: url, content: "")
        }
        notifyChange(url.deletingLastPathComponent())
    }

    public func readText(at url: URL) throws -> String {
        guard fm.fileExists(atPath: url.path) else {
            throw ITermError.fileNotFound(displayPath(for: url))
        }
        if isDirectory(at: url) {
            throw ITermError.isDirectory(displayPath(for: url))
        }
        let data = try Data(contentsOf: url)
        guard let str = String(data: data, encoding: .utf8) else {
            throw ITermError.ioError("File is binary or not valid UTF-8: \(displayPath(for: url))")
        }
        return str
    }

    public func readData(at url: URL) throws -> Data {
        guard fm.fileExists(atPath: url.path) else {
            throw ITermError.fileNotFound(displayPath(for: url))
        }
        if isDirectory(at: url) {
            throw ITermError.isDirectory(displayPath(for: url))
        }
        return try Data(contentsOf: url)
    }

    public func writeText(_ text: String, to url: URL, append: Bool = false) throws {
        let parent = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: parent.path) {
            throw ITermError.directoryNotFound(displayPath(for: parent))
        }
        if isDirectory(at: url) {
            throw ITermError.isDirectory(displayPath(for: url))
        }

        if append && fm.fileExists(atPath: url.path) {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            if let data = text.data(using: .utf8) {
                try handle.write(contentsOf: data)
            }
        } else {
            guard let data = text.data(using: .utf8) else {
                throw ITermError.ioError("Failed to encode UTF-8 text")
            }
            try data.write(to: url, options: .atomic)
        }
        notifyChange(parent)
    }

    public func writeData(_ data: Data, to url: URL) throws {
        let parent = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: parent.path) {
            try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        }
        try data.write(to: url, options: .atomic)
        notifyChange(parent)
    }

    public func deleteItem(at url: URL, recursive: Bool = false) throws {
        guard fm.fileExists(atPath: url.path) else {
            throw ITermError.fileNotFound(displayPath(for: url))
        }
        if isDirectory(at: url) && !recursive {
            let contents = (try? fm.contentsOfDirectory(atPath: url.path)) ?? []
            if !contents.isEmpty {
                throw ITermError.isDirectory("\(displayPath(for: url)) (use -r to remove non-empty directory)")
            }
        }
        try fm.removeItem(at: url)
        notifyChange(url.deletingLastPathComponent())
    }

    public func copyItem(from source: URL, to destination: URL, recursive: Bool = false) throws {
        guard fm.fileExists(atPath: source.path) else {
            throw ITermError.fileNotFound(displayPath(for: source))
        }
        if isDirectory(at: source) && !recursive {
            throw ITermError.isDirectory("\(displayPath(for: source)) (omitting directory; use -r)")
        }
        let target = isDirectory(at: destination)
            ? destination.appendingPathComponent(source.lastPathComponent)
            : destination
        if fm.fileExists(atPath: target.path) {
            try fm.removeItem(at: target)
        }
        try fm.copyItem(at: source, to: target)
        notifyChange(target.deletingLastPathComponent())
    }

    public func moveItem(from source: URL, to destination: URL) throws {
        guard fm.fileExists(atPath: source.path) else {
            throw ITermError.fileNotFound(displayPath(for: source))
        }
        let target = isDirectory(at: destination)
            ? destination.appendingPathComponent(source.lastPathComponent)
            : destination
        if fm.fileExists(atPath: target.path) {
            try fm.removeItem(at: target)
        }
        try fm.moveItem(at: source, to: target)
        notifyChange(source.deletingLastPathComponent())
        notifyChange(target.deletingLastPathComponent())
    }

    public func setPermissions(_ modeString: String, at url: URL) throws {
        guard fm.fileExists(atPath: url.path) else {
            throw ITermError.fileNotFound(displayPath(for: url))
        }
        let current = try entry(at: url).permissions
        let newMode: Int

        if let octal = Int(modeString, radix: 8), modeString.allSatisfy({ $0 >= "0" && $0 <= "7" }) {
            newMode = octal
        } else if modeString == "+x" || modeString == "a+x" || modeString == "u+x" {
            newMode = current | 0o111
        } else if modeString == "-x" {
            newMode = current & ~0o111
        } else if modeString == "+w" {
            newMode = current | 0o200
        } else if modeString == "-w" {
            newMode = current & ~0o222
        } else if modeString == "+r" {
            newMode = current | 0o444
        } else {
            throw ITermError.invalidArgument("chmod: invalid mode '\(modeString)'")
        }

        try fm.setAttributes([.posixPermissions: newMode], ofItemAtPath: url.path)
        notifyChange(url.deletingLastPathComponent())
    }

    /// Expands simple glob patterns (`*`, `?`) in a directory.
    public func expandGlob(_ pattern: String, currentDirectory: URL) -> [String] {
        guard pattern.contains("*") || pattern.contains("?") else {
            return [pattern]
        }

        let nsPattern = pattern as NSString
        let dirPart = nsPattern.deletingLastPathComponent
        let filePattern = nsPattern.lastPathComponent

        let searchDir = dirPart.isEmpty ? currentDirectory : resolveURL(dirPart, currentDirectory: currentDirectory)
        guard let entries = try? listDirectory(at: searchDir, includeHidden: filePattern.hasPrefix(".")) else {
            return [pattern]
        }

        let regexPattern = "^" + NSRegularExpression.escapedPattern(for: filePattern)
            .replacingOccurrences(of: "\\*", with: ".*")
            .replacingOccurrences(of: "\\?", with: ".") + "$"

        guard let regex = try? NSRegularExpression(pattern: regexPattern) else {
            return [pattern]
        }

        let matches = entries.compactMap { entry -> String? in
            let range = NSRange(location: 0, length: entry.name.utf16.count)
            guard regex.firstMatch(in: entry.name, range: range) != nil else { return nil }
            return dirPart.isEmpty ? entry.name : (dirPart as NSString).appendingPathComponent(entry.name)
        }

        return matches.isEmpty ? [pattern] : matches
    }

    private func notifyChange(_ url: URL) {
        lock.lock()
        let subject = didChange
        lock.unlock()
        DispatchQueue.main.async {
            subject.send(url)
        }
    }
}
