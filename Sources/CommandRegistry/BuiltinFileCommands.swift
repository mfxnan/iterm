import Foundation
import AppCore
import FileSystem

public struct LsCommand: TerminalCommand {
    public let name = "ls"
    public let summary = "List directory contents"
    public let usage = "ls [-l] [-a] [-h] [-1] [path...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var longFormat = false
        var showHidden = false
        var humanReadable = false
        var onePerLine = false
        var paths: [String] = []

        for arg in args {
            if arg.hasPrefix("-") && arg.count > 1 {
                for ch in arg.dropFirst() {
                    switch ch {
                    case "l": longFormat = true
                    case "a": showHidden = true
                    case "h": humanReadable = true
                    case "1": onePerLine = true
                    default:
                        return CommandResult(exitCode: 1, stderr: "ls: illegal option -- \(ch)\nusage: \(usage)\n")
                    }
                }
            } else {
                paths.append(arg)
            }
        }

        if paths.isEmpty { paths = ["."] }
        var output = ""
        var stderr = ""
        var exitCode: Int32 = 0

        let formatter = DateFormatter()
        formatter.dateFormat = "MMM dd HH:mm"

        for (idx, rawPath) in paths.enumerated() {
            let url = context.fileSystem.resolveURL(rawPath, currentDirectory: context.currentDirectory)
            do {
                if !context.fileSystem.exists(at: url) {
                    throw ITermError.fileNotFound(rawPath)
                }

                let entries: [FileEntry]
                if context.fileSystem.isDirectory(at: url) {
                    if paths.count > 1 {
                        output += (idx > 0 ? "\n" : "") + "\(rawPath):\n"
                    }
                    entries = try context.fileSystem.listDirectory(at: url, includeHidden: showHidden)
                } else {
                    entries = [try context.fileSystem.entry(at: url)]
                }

                if longFormat {
                    output += "total \(entries.count)\n"
                    for entry in entries {
                        let sizeStr = humanReadable ? entry.formattedSize : "\(entry.size)"
                        let paddedSize = sizeStr.padding(toLength: 7, withPad: " ", startingAt: 0)
                        let dateStr = formatter.string(from: entry.modifiedAt)
                        let coloredName = colorize(entry)
                        output += "\(entry.permissionString)  1 \(entry.owner)  staff  \(paddedSize) \(dateStr) \(coloredName)\n"
                    }
                } else if onePerLine {
                    for entry in entries {
                        output += "\(colorize(entry))\n"
                    }
                } else {
                    let names = entries.map { colorize($0) }
                    if !names.isEmpty {
                        output += names.joined(separator: "  ") + "\n"
                    }
                }
            } catch {
                stderr += "ls: \(error.localizedDescription)\n"
                exitCode = 1
            }
        }

        return CommandResult(exitCode: exitCode, stdout: output, stderr: stderr)
    }

    private func colorize(_ entry: FileEntry) -> String {
        if entry.isDirectory {
            return "\u{001B}[1;34m\(entry.name)/\u{001B}[0m"
        } else if (entry.permissions & 0o111) != 0 {
            return "\u{001B}[1;32m\(entry.name)\u{001B}[0m"
        } else if entry.name.hasPrefix(".") {
            return "\u{001B}[2;37m\(entry.name)\u{001B}[0m"
        }
        return entry.name
    }
}

public struct CdCommand: TerminalCommand {
    public let name = "cd"
    public let summary = "Change current working directory"
    public let usage = "cd [dir | ~ | -]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let targetRaw = args.first ?? "~"
        let targetURL: URL

        if targetRaw == "-" {
            targetURL = context.previousDirectory
        } else {
            targetURL = context.fileSystem.resolveURL(targetRaw, currentDirectory: context.currentDirectory)
        }

        guard context.fileSystem.exists(at: targetURL) else {
            return CommandResult(exitCode: 1, stderr: "cd: no such file or directory: \(targetRaw)\n")
        }
        guard context.fileSystem.isDirectory(at: targetURL) else {
            return CommandResult(exitCode: 1, stderr: "cd: not a directory: \(targetRaw)\n")
        }

        context.previousDirectory = context.currentDirectory
        context.currentDirectory = targetURL
        context.environment["PWD"] = context.fileSystem.displayPath(for: targetURL)
        context.environment["OLDPWD"] = context.fileSystem.displayPath(for: context.previousDirectory)

        if targetRaw == "-" {
            return CommandResult(exitCode: 0, stdout: "\(context.fileSystem.displayPath(for: targetURL))\n")
        }
        return .success
    }
}

public struct PwdCommand: TerminalCommand {
    public let name = "pwd"
    public let summary = "Print working directory"
    public let usage = "pwd [-P]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        if args.contains("-P") {
            return CommandResult(stdout: context.currentDirectory.path + "\n")
        }
        return CommandResult(stdout: context.fileSystem.displayPath(for: context.currentDirectory) + "\n")
    }
}

public struct MkdirCommand: TerminalCommand {
    public let name = "mkdir"
    public let summary = "Create directories"
    public let usage = "mkdir [-p] directory..."

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var intermediates = false
        var dirs: [String] = []

        for arg in args {
            if arg == "-p" {
                intermediates = true
            } else if arg.hasPrefix("-") {
                return CommandResult(exitCode: 1, stderr: "mkdir: invalid option '\(arg)'\n")
            } else {
                dirs.append(arg)
            }
        }

        guard !dirs.isEmpty else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }

        for dir in dirs {
            let url = context.fileSystem.resolveURL(dir, currentDirectory: context.currentDirectory)
            try context.fileSystem.createDirectory(at: url, intermediates: intermediates)
        }
        return .success
    }
}

public struct TouchCommand: TerminalCommand {
    public let name = "touch"
    public let summary = "Create empty files or update timestamps"
    public let usage = "touch file..."

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard !args.isEmpty else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        for file in args {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            try context.fileSystem.touch(at: url)
        }
        return .success
    }
}

public struct RmCommand: TerminalCommand {
    public let name = "rm"
    public let summary = "Remove files or directories"
    public let usage = "rm [-r|-R] [-f] path..."

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var recursive = false
        var force = false
        var targets: [String] = []

        for arg in args {
            if arg.hasPrefix("-") && arg.count > 1 {
                for ch in arg.dropFirst() {
                    switch ch {
                    case "r", "R": recursive = true
                    case "f": force = true
                    default:
                        return CommandResult(exitCode: 1, stderr: "rm: illegal option -- \(ch)\n")
                    }
                }
            } else {
                targets.append(arg)
            }
        }

        guard !targets.isEmpty else {
            return force ? .success : CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }

        var stderr = ""
        var exitCode: Int32 = 0
        for target in targets {
            let url = context.fileSystem.resolveURL(target, currentDirectory: context.currentDirectory)
            if url == context.fileSystem.rootURL || url == context.fileSystem.homeURL {
                stderr += "rm: refusing to remove protected directory '\(target)'\n"
                exitCode = 1
                continue
            }
            do {
                try context.fileSystem.deleteItem(at: url, recursive: recursive)
            } catch {
                if !force {
                    stderr += "rm: \(error.localizedDescription)\n"
                    exitCode = 1
                }
            }
        }
        return CommandResult(exitCode: exitCode, stderr: stderr)
    }
}

public struct CpCommand: TerminalCommand {
    public let name = "cp"
    public let summary = "Copy files or directories"
    public let usage = "cp [-r] source... destination"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var recursive = false
        var paths: [String] = []

        for arg in args {
            if arg == "-r" || arg == "-R" || arg == "-a" {
                recursive = true
            } else {
                paths.append(arg)
            }
        }

        guard paths.count >= 2 else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }

        let dstURL = context.fileSystem.resolveURL(paths.last!, currentDirectory: context.currentDirectory)
        for src in paths.dropLast() {
            let srcURL = context.fileSystem.resolveURL(src, currentDirectory: context.currentDirectory)
            try context.fileSystem.copyItem(from: srcURL, to: dstURL, recursive: recursive)
        }
        return .success
    }
}

public struct MvCommand: TerminalCommand {
    public let name = "mv"
    public let summary = "Move or rename files and directories"
    public let usage = "mv source... destination"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        let paths = args.filter { !$0.hasPrefix("-") }
        guard paths.count >= 2 else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }

        let dstURL = context.fileSystem.resolveURL(paths.last!, currentDirectory: context.currentDirectory)
        for src in paths.dropLast() {
            let srcURL = context.fileSystem.resolveURL(src, currentDirectory: context.currentDirectory)
            try context.fileSystem.moveItem(from: srcURL, to: dstURL)
        }
        return .success
    }
}

public struct CatCommand: TerminalCommand {
    public let name = "cat"
    public let summary = "Concatenate and print files"
    public let usage = "cat [-n] [file...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var numberLines = false
        var files: [String] = []

        for arg in args {
            if arg == "-n" {
                numberLines = true
            } else {
                files.append(arg)
            }
        }

        var rawOutput = ""
        if files.isEmpty {
            rawOutput = stdin
        } else {
            for file in files {
                if file == "-" {
                    rawOutput += stdin
                } else {
                    let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
                    rawOutput += try context.fileSystem.readText(at: url)
                }
            }
        }

        if numberLines {
            let lines = rawOutput.components(separatedBy: "\n")
            let formatted = lines.enumerated().map { idx, line in
                String(format: "%6d  %@", idx + 1, line)
            }.joined(separator: "\n")
            return CommandResult(stdout: formatted)
        }
        return CommandResult(stdout: rawOutput)
    }
}

public struct ChmodCommand: TerminalCommand {
    public let name = "chmod"
    public let summary = "Change file mode bits"
    public let usage = "chmod mode file..."

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard args.count >= 2 else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        let mode = args[0]
        for file in args.dropFirst() {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            try context.fileSystem.setPermissions(mode, at: url)
        }
        return .success
    }
}

public struct GrepCommand: TerminalCommand {
    public let name = "grep"
    public let summary = "Search for patterns in files or stdin"
    public let usage = "grep [-i] [-n] [-v] [-c] [-r] pattern [file...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var ignoreCase = false
        var lineNumbers = false
        var invertMatch = false
        var countOnly = false
        var recursive = false
        var positional: [String] = []

        for arg in args {
            if arg.hasPrefix("-") && arg.count > 1 {
                for ch in arg.dropFirst() {
                    switch ch {
                    case "i": ignoreCase = true
                    case "n": lineNumbers = true
                    case "v": invertMatch = true
                    case "c": countOnly = true
                    case "r", "R": recursive = true
                    default:
                        return CommandResult(exitCode: 1, stderr: "grep: invalid option -- \(ch)\n")
                    }
                }
            } else {
                positional.append(arg)
            }
        }

        guard let pattern = positional.first else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }

        let regexOptions: NSRegularExpression.Options = ignoreCase ? [.caseInsensitive] : []
        let regex = try? NSRegularExpression(pattern: pattern, options: regexOptions)

        func matches(_ line: String) -> Bool {
            let matched: Bool
            if let regex {
                let range = NSRange(location: 0, length: line.utf16.count)
                matched = regex.firstMatch(in: line, range: range) != nil
            } else {
                matched = ignoreCase ? line.localizedCaseInsensitiveContains(pattern) : line.contains(pattern)
            }
            return invertMatch ? !matched : matched
        }

        let files = Array(positional.dropFirst())
        if files.isEmpty {
            let lines = stdin.components(separatedBy: "\n")
            var out = ""
            var count = 0
            for (i, line) in lines.enumerated() where !(i == lines.count - 1 && line.isEmpty) {
                if matches(line) {
                    count += 1
                    if !countOnly {
                        out += lineNumbers ? "\u{001B}[32m\(i + 1)\u{001B}[0m:\(line)\n" : "\(line)\n"
                    }
                }
            }
            if countOnly { out = "\(count)\n" }
            return CommandResult(exitCode: count > 0 ? 0 : 1, stdout: out)
        }

        var targetURLs: [(String, URL)] = []
        for file in files {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            if context.fileSystem.isDirectory(at: url) {
                if recursive {
                    collectFiles(in: url, base: file, fileSystem: context.fileSystem, into: &targetURLs)
                } else {
                    return CommandResult(exitCode: 1, stderr: "grep: \(file): Is a directory\n")
                }
            } else {
                targetURLs.append((file, url))
            }
        }

        var out = ""
        var totalMatches = 0
        let showFilename = targetURLs.count > 1

        for (label, url) in targetURLs {
            let content = (try? context.fileSystem.readText(at: url)) ?? ""
            let lines = content.components(separatedBy: "\n")
            var fileCount = 0
            for (i, line) in lines.enumerated() where !(i == lines.count - 1 && line.isEmpty) {
                if matches(line) {
                    fileCount += 1
                    totalMatches += 1
                    if !countOnly {
                        var prefix = ""
                        if showFilename { prefix += "\u{001B}[35m\(label)\u{001B}[0m:" }
                        if lineNumbers { prefix += "\u{001B}[32m\(i + 1)\u{001B}[0m:" }
                        out += "\(prefix)\(line)\n"
                    }
                }
            }
            if countOnly {
                out += showFilename ? "\(label):\(fileCount)\n" : "\(fileCount)\n"
            }
        }

        return CommandResult(exitCode: totalMatches > 0 ? 0 : 1, stdout: out)
    }

    private func collectFiles(in dir: URL, base: String, fileSystem: SandboxFileSystem, into result: inout [(String, URL)]) {
        guard let entries = try? fileSystem.listDirectory(at: dir, includeHidden: false) else { return }
        for entry in entries {
            let rel = base.hasSuffix("/") ? base + entry.name : base + "/" + entry.name
            if entry.isDirectory {
                collectFiles(in: entry.url, base: rel, fileSystem: fileSystem, into: &result)
            } else {
                result.append((rel, entry.url))
            }
        }
    }
}

public struct FindCommand: TerminalCommand {
    public let name = "find"
    public let summary = "Search for files in a directory hierarchy"
    public let usage = "find [path] [-name pattern] [-type f|d]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        var searchRoot = "."
        var namePattern: String?
        var typeFilter: String?

        var i = 0
        if let first = args.first, !first.hasPrefix("-") {
            searchRoot = first
            i = 1
        }

        while i < args.count {
            let arg = args[i]
            if arg == "-name", i + 1 < args.count {
                namePattern = args[i + 1]
                i += 2
            } else if arg == "-type", i + 1 < args.count {
                typeFilter = args[i + 1]
                i += 2
            } else {
                i += 1
            }
        }

        let rootURL = context.fileSystem.resolveURL(searchRoot, currentDirectory: context.currentDirectory)
        guard context.fileSystem.exists(at: rootURL) else {
            return CommandResult(exitCode: 1, stderr: "find: \(searchRoot): No such file or directory\n")
        }

        var output = ""
        let basePrefix = searchRoot == "." ? "." : searchRoot

        func matches(_ entry: FileEntry) -> Bool {
            if let typeFilter {
                if typeFilter == "d" && !entry.isDirectory { return false }
                if typeFilter == "f" && entry.isDirectory { return false }
            }
            if let namePattern {
                let regexStr = "^" + NSRegularExpression.escapedPattern(for: namePattern)
                    .replacingOccurrences(of: "\\*", with: ".*")
                    .replacingOccurrences(of: "\\?", with: ".") + "$"
                if let regex = try? NSRegularExpression(pattern: regexStr) {
                    let range = NSRange(location: 0, length: entry.name.utf16.count)
                    if regex.firstMatch(in: entry.name, range: range) == nil { return false }
                }
            }
            return true
        }

        func walk(_ url: URL, display: String) {
            if context.cancellationToken.isCancelled { return }
            if let entry = try? context.fileSystem.entry(at: url), matches(entry) {
                output += display + "\n"
            }
            if context.fileSystem.isDirectory(at: url),
               let children = try? context.fileSystem.listDirectory(at: url, includeHidden: true) {
                for child in children {
                    let childDisplay = display == "/" ? "/\(child.name)" : "\(display)/\(child.name)"
                    walk(child.url, display: childDisplay)
                }
            }
        }

        walk(rootURL, display: basePrefix)
        return CommandResult(stdout: output)
    }
}
