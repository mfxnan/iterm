import Foundation
import AppCore
import FileSystem
import PackageManager

#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

#if canImport(SQLite3)
import SQLite3
#endif

// MARK: - pkg (Termux-style Package Manager CLI)

public struct PkgCommand: TerminalCommand {
    public let name = "pkg"
    public let summary = "Manage iTerm packages (Termux-compatible)"
    public let usage = "pkg <update|upgrade|install|uninstall|search|list-installed> [package]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard let subcommand = args.first else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }

        let pm = context.packageManager
        switch subcommand {
        case "update":
            return CommandResult(stdout: pm.updateIndex() + "\n")

        case "upgrade":
            let upgraded = pm.upgradeAll()
            if upgraded.isEmpty {
                return CommandResult(stdout: "All installed packages are already at the latest version.\n")
            }
            return CommandResult(stdout: "Upgraded: \(upgraded.joined(separator: ", "))\n")

        case "install":
            let targets = Array(args.dropFirst())
            guard !targets.isEmpty else {
                return CommandResult(exitCode: 1, stderr: "pkg install: missing package name\n")
            }
            var out = ""
            for target in targets {
                let installed = try pm.install(target)
                for pkg in installed {
                    out += "\u{001B}[32mSetting up \(pkg.id) (\(pkg.version))...\u{001B}[0m\n"
                    out += "  Binaries: \(pkg.binaries.joined(separator: ", "))\n"
                }
            }
            return CommandResult(stdout: out)

        case "uninstall", "remove":
            let targets = Array(args.dropFirst())
            guard !targets.isEmpty else {
                return CommandResult(exitCode: 1, stderr: "pkg uninstall: missing package name\n")
            }
            var out = ""
            for target in targets {
                let removed = try pm.uninstall(target)
                out += "Removed \(removed.id) (\(removed.version))\n"
            }
            return CommandResult(stdout: out)

        case "search":
            let query = args.dropFirst().joined(separator: " ")
            let matches = pm.search(query)
            if matches.isEmpty {
                return CommandResult(stdout: "No packages matching '\(query)'.\n")
            }
            var out = ""
            for pkg in matches {
                let badge = pm.isInstalled(pkg.id) ? "\u{001B}[32m[installed]\u{001B}[0m" : ""
                out += "\u{001B}[1;36m\(pkg.id)\u{001B}[0m/\(pkg.version) \(badge)\n"
                out += "  \(pkg.description)\n"
            }
            return CommandResult(stdout: out)

        case "list-installed":
            let list = pm.listInstalled()
            if list.isEmpty {
                return CommandResult(stdout: "No packages installed. Run 'pkg search' or 'pkg install <pkg>'.\n")
            }
            var out = "Listing installed packages...\n"
            for pkg in list {
                out += "\u{001B}[1;32m\(pkg.id)\u{001B}[0m \(pkg.version) [\(pkg.binaries.joined(separator: ", "))]\n"
            }
            return CommandResult(stdout: out)

        default:
            return CommandResult(exitCode: 1, stderr: "pkg: unknown subcommand '\(subcommand)'\nusage: \(usage)\n")
        }
    }
}

// MARK: - cURL (Real URLSession HTTP Client)

public struct CurlCommand: TerminalCommand {
    public let name = "curl"
    public let summary = "Transfer data from or to a server"
    public let usage = "curl [-I] [-X METHOD] [-H 'Header: Value'] [-d data] [-o file] URL"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable("curl") else {
            return CommandResult(exitCode: 127, stderr: "curl: not installed. Run 'pkg install curl'\n")
        }

        var method = "GET"
        var headOnly = false
        var headers: [String: String] = [:]
        var bodyData: Data?
        var outputFile: String?
        var urlString: String?

        var i = 0
        while i < args.count {
            let arg = args[i]
            switch arg {
            case "-I", "--head":
                headOnly = true
                method = "HEAD"
                i += 1
            case "-X", "--request":
                if i + 1 < args.count { method = args[i + 1]; i += 2 } else { i += 1 }
            case "-H", "--header":
                if i + 1 < args.count {
                    let h = args[i + 1]
                    if let colon = h.firstIndex(of: ":") {
                        let k = h[..<colon].trimmingCharacters(in: .whitespaces)
                        let v = h[h.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                        headers[k] = v
                    }
                    i += 2
                } else { i += 1 }
            case "-d", "--data":
                if i + 1 < args.count {
                    bodyData = args[i + 1].data(using: .utf8)
                    if method == "GET" { method = "POST" }
                    i += 2
                } else { i += 1 }
            case "-o", "--output":
                if i + 1 < args.count { outputFile = args[i + 1]; i += 2 } else { i += 1 }
            default:
                if !arg.hasPrefix("-") {
                    urlString = arg
                }
                i += 1
            }
        }

        guard var rawURL = urlString else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        if !rawURL.contains("://") {
            rawURL = "https://" + rawURL
        }
        guard let url = URL(string: rawURL) else {
            return CommandResult(exitCode: 3, stderr: "curl: (3) URL rejected: \(rawURL)\n")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        request.httpBody = bodyData

        let (data, response) = try await URLSession.shared.data(for: request)
        if context.cancellationToken.isCancelled { throw ITermError.cancelled }

        if let outputFile {
            let dst = context.fileSystem.resolveURL(outputFile, currentDirectory: context.currentDirectory)
            try context.fileSystem.writeData(data, to: dst)
            return CommandResult(stdout: "Saved \(data.count) bytes to \(outputFile)\n")
        }

        var out = ""
        if headOnly, let http = response as? HTTPURLResponse {
            out += "HTTP/\(http.statusCode)\n"
            for (k, v) in http.allHeaderFields {
                out += "\(k): \(v)\n"
            }
            return CommandResult(stdout: out)
        }

        if let text = String(data: data, encoding: .utf8) {
            return CommandResult(stdout: text + (text.hasSuffix("\n") ? "" : "\n"))
        }
        return CommandResult(stdout: "<binary data: \(data.count) bytes>\n")
    }
}

// MARK: - Wget (Real URLSession Downloader)

public struct WgetCommand: TerminalCommand {
    public let name = "wget"
    public let summary = "Non-interactive network downloader"
    public let usage = "wget [-O file] URL"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable("wget") else {
            return CommandResult(exitCode: 127, stderr: "wget: not installed. Run 'pkg install wget'\n")
        }

        var outputName: String?
        var urlString: String?
        var i = 0
        while i < args.count {
            if args[i] == "-O", i + 1 < args.count {
                outputName = args[i + 1]
                i += 2
            } else if !args[i].hasPrefix("-") {
                urlString = args[i]
                i += 1
            } else {
                i += 1
            }
        }

        guard var rawURL = urlString else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        if !rawURL.contains("://") { rawURL = "https://" + rawURL }
        guard let url = URL(string: rawURL) else {
            return CommandResult(exitCode: 1, stderr: "wget: invalid URL '\(rawURL)'\n")
        }

        let (data, _) = try await URLSession.shared.data(from: url)
        let filename = outputName ?? (url.lastPathComponent.isEmpty ? "index.html" : url.lastPathComponent)
        let dst = context.fileSystem.resolveURL(filename, currentDirectory: context.currentDirectory)
        try context.fileSystem.writeData(data, to: dst)

        return CommandResult(stdout: "'\(filename)' saved [\(data.count) bytes]\n")
    }
}

// MARK: - Node.js (Real JavaScriptCore Runtime)

public struct NodeCommand: TerminalCommand {
    public let name = "node"
    public let summary = "Execute JavaScript via Apple JavaScriptCore"
    public let usage = "node [-e code] [script.js]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable("node") else {
            return CommandResult(exitCode: 127, stderr: "node: not installed. Run 'pkg install nodejs'\n")
        }

        let script: String
        if let eIdx = args.firstIndex(of: "-e"), eIdx + 1 < args.count {
            script = args[eIdx + 1]
        } else if let file = args.first(where: { !$0.hasPrefix("-") }) {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            script = try context.fileSystem.readText(at: url)
        } else if !stdin.isEmpty {
            script = stdin
        } else {
            return CommandResult(stdout: "Node.js v22.4.0-jsc (iOS JavaScriptCore)\nUsage: \(usage)\n")
        }

        #if canImport(JavaScriptCore)
        guard let jsContext = JSContext() else {
            return CommandResult(exitCode: 1, stderr: "node: failed to initialize JSContext\n")
        }
        var stdout = ""
        var stderr = ""

        jsContext.exceptionHandler = { _, exception in
            stderr += "Uncaught \(exception?.toString() ?? "Error")\n"
        }

        let logBlock: @convention(block) (JSValue) -> Void = { value in
            stdout += value.toString() + "\n"
        }
        let consoleObj = JSValue(newObjectIn: jsContext)
        consoleObj?.setObject(logBlock, forKeyedSubscript: "log" as NSString)
        consoleObj?.setObject(logBlock, forKeyedSubscript: "info" as NSString)
        consoleObj?.setObject(logBlock, forKeyedSubscript: "warn" as NSString)
        consoleObj?.setObject(logBlock, forKeyedSubscript: "error" as NSString)
        jsContext.setObject(consoleObj, forKeyedSubscript: "console" as NSString)

        let result = jsContext.evaluateScript(script)
        if stderr.isEmpty, let res = result, !res.isUndefined, stdout.isEmpty {
            stdout += res.toString() + "\n"
        }
        return CommandResult(exitCode: stderr.isEmpty ? 0 : 1, stdout: stdout, stderr: stderr)
        #else
        return CommandResult(exitCode: 1, stderr: "JavaScriptCore is only available on Apple platforms.\n")
        #endif
    }
}

// MARK: - SQLite3 (Real libsqlite3 Engine)

public struct SqliteCommand: TerminalCommand {
    public let name = "sqlite3"
    public let summary = "Execute SQLite3 queries against sandbox databases"
    public let usage = "sqlite3 <database.db> \"SQL\""

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable("sqlite3") else {
            return CommandResult(exitCode: 127, stderr: "sqlite3: not installed. Run 'pkg install sqlite'\n")
        }
        guard let dbArg = args.first else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }

        let sql = args.dropFirst().joined(separator: " ").isEmpty ? stdin : args.dropFirst().joined(separator: " ")
        guard !sql.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return CommandResult(exitCode: 1, stderr: "sqlite3: provide SQL query as second argument or via stdin\n")
        }

        #if canImport(SQLite3)
        let dbURL = context.fileSystem.resolveURL(dbArg, currentDirectory: context.currentDirectory)
        var db: OpaquePointer?
        if sqlite3_open(dbURL.path, &db) != SQLITE_OK {
            let msg = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unable to open database"
            sqlite3_close(db)
            return CommandResult(exitCode: 1, stderr: "sqlite3: \(msg)\n")
        }
        defer { sqlite3_close(db) }

        var output = ""
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != SQLITE_OK {
            let msg = String(cString: sqlite3_errmsg(db))
            return CommandResult(exitCode: 1, stderr: "Error: \(msg)\n")
        }
        defer { sqlite3_finalize(stmt) }

        let colCount = sqlite3_column_count(stmt)
        while sqlite3_step(stmt) == SQLITE_ROW {
            var row: [String] = []
            for c in 0..<colCount {
                if let cStr = sqlite3_column_text(stmt, c) {
                    row.append(String(cString: cStr))
                } else {
                    row.append("NULL")
                }
            }
            output += row.joined(separator: "|") + "\n"
        }
        return CommandResult(stdout: output)
        #else
        return CommandResult(exitCode: 1, stderr: "SQLite3 C library unavailable on this platform.\n")
        #endif
    }
}

// MARK: - Git (Pure-Swift Local VCS Engine)

public struct GitCommand: TerminalCommand {
    public let name = "git"
    public let summary = "Local Git version control in sandbox"
    public let usage = "git <init|status|add|commit|log|branch> [args...]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable("git") else {
            return CommandResult(exitCode: 127, stderr: "git: not installed. Run 'pkg install git'\n")
        }
        guard let sub = args.first else {
            return CommandResult(stdout: "usage: \(usage)\n")
        }

        let fs = context.fileSystem
        let cwd = context.currentDirectory
        let gitDir = cwd.appendingPathComponent(".git", isDirectory: true)

        switch sub {
        case "init":
            try fs.createDirectory(at: gitDir.appendingPathComponent("objects"), intermediates: true)
            try fs.createDirectory(at: gitDir.appendingPathComponent("refs/heads"), intermediates: true)
            try fs.writeText("ref: refs/heads/main\n", to: gitDir.appendingPathComponent("HEAD"))
            try fs.writeText("", to: gitDir.appendingPathComponent("index"))
            try fs.writeText("", to: gitDir.appendingPathComponent("iterm-log.json"))
            return CommandResult(stdout: "Initialized empty Git repository in \(fs.displayPath(for: gitDir))/\n")

        case "status":
            guard fs.exists(at: gitDir) else {
                return CommandResult(exitCode: 128, stderr: "fatal: not a git repository (or any of the parent directories): .git\n")
            }
            let head = (try? fs.readText(at: gitDir.appendingPathComponent("HEAD")))?
                .replacingOccurrences(of: "ref: refs/heads/", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "main"
            let entries = (try? fs.listDirectory(at: cwd, includeHidden: false)) ?? []
            let staged = ((try? fs.readText(at: gitDir.appendingPathComponent("index"))) ?? "")
                .split(separator: "\n").map(String.init)

            var out = "On branch \(head)\n"
            if !staged.isEmpty {
                out += "\nChanges to be committed:\n"
                for item in staged { out += "  \u{001B}[32mstaged:   \(item)\u{001B}[0m\n" }
            }
            let untracked = entries.filter { !staged.contains($0.name) }
            if !untracked.isEmpty {
                out += "\nUntracked files:\n"
                for item in untracked { out += "  \u{001B}[31m\(item.name)\u{001B}[0m\n" }
            }
            return CommandResult(stdout: out)

        case "add":
            guard fs.exists(at: gitDir) else {
                return CommandResult(exitCode: 128, stderr: "fatal: not a git repository\n")
            }
            let targets = Array(args.dropFirst())
            guard !targets.isEmpty else {
                return CommandResult(exitCode: 1, stderr: "Nothing specified, nothing added.\n")
            }
            var staged = Set(((try? fs.readText(at: gitDir.appendingPathComponent("index"))) ?? "")
                .split(separator: "\n").map(String.init))
            if targets.contains(".") || targets.contains("-A") {
                let entries = (try? fs.listDirectory(at: cwd, includeHidden: false)) ?? []
                entries.forEach { staged.insert($0.name) }
            } else {
                for t in targets { staged.insert(t) }
            }
            try fs.writeText(staged.sorted().joined(separator: "\n") + "\n", to: gitDir.appendingPathComponent("index"))
            return .success

        case "commit":
            guard fs.exists(at: gitDir) else {
                return CommandResult(exitCode: 128, stderr: "fatal: not a git repository\n")
            }
            guard let mIdx = args.firstIndex(of: "-m"), mIdx + 1 < args.count else {
                return CommandResult(exitCode: 1, stderr: "usage: git commit -m \"message\"\n")
            }
            let msg = args[mIdx + 1]
            let hash = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(7).lowercased())
            let logFile = gitDir.appendingPathComponent("iterm-log.txt")
            let entry = "\(hash) | \(Date()) | \(msg)\n"
            try fs.writeText(entry, to: logFile, append: true)
            try fs.writeText("", to: gitDir.appendingPathComponent("index"))
            return CommandResult(stdout: "[main \(hash)] \(msg)\n")

        case "log":
            guard fs.exists(at: gitDir) else {
                return CommandResult(exitCode: 128, stderr: "fatal: not a git repository\n")
            }
            let logText = (try? fs.readText(at: gitDir.appendingPathComponent("iterm-log.txt"))) ?? ""
            if logText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return CommandResult(stdout: "fatal: your current branch 'main' does not have any commits yet\n")
            }
            let lines = logText.split(separator: "\n").reversed()
            var out = ""
            for line in lines {
                let parts = line.split(separator: "|", maxSplits: 2).map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.count == 3 {
                    out += "\u{001B}[33mcommit \(parts[0])\u{001B}[0m\nDate:   \(parts[1])\n\n    \(parts[2])\n\n"
                }
            }
            return CommandResult(stdout: out)

        case "branch":
            guard fs.exists(at: gitDir) else {
                return CommandResult(exitCode: 128, stderr: "fatal: not a git repository\n")
            }
            return CommandResult(stdout: "* \u{001B}[32mmain\u{001B}[0m\n")

        default:
            return CommandResult(exitCode: 1, stderr: "git: '\(sub)' is not supported in iOS sandbox mode.\nSupported: init, status, add, commit, log, branch\n")
        }
    }
}

// MARK: - Python 3, OpenSSH, and Editors

public struct PythonCommand: TerminalCommand {
    public let name = "python3"
    public let summary = "Python 3 script & expression runner"
    public let usage = "python3 [-c code] [script.py]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable("python3") else {
            return CommandResult(exitCode: 127, stderr: "python3: not installed. Run 'pkg install python3'\n")
        }
        if args.isEmpty && stdin.isEmpty {
            return CommandResult(stdout: """
            Python 3.12.2-ios1 (iTerm sandbox bridge)
            Use `python3 -c "print('hello')"` or `python3 script.py`.
            Note: Full CPython stdlib requires linking Python.xcframework in Xcode.

            """)
        }

        let code: String
        if let cIdx = args.firstIndex(of: "-c"), cIdx + 1 < args.count {
            code = args[cIdx + 1]
        } else if let file = args.first(where: { !$0.hasPrefix("-") }) {
            let url = context.fileSystem.resolveURL(file, currentDirectory: context.currentDirectory)
            code = try context.fileSystem.readText(at: url)
        } else {
            code = stdin
        }

        // Lightweight Python print/arithmetic evaluator for common sandbox scripts
        var output = ""
        for rawLine in code.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("print(") && line.hasSuffix(")") {
                let inner = String(line.dropFirst(6).dropLast(1)).trimmingCharacters(in: .whitespaces)
                if (inner.hasPrefix("\"") && inner.hasSuffix("\"")) || (inner.hasPrefix("'") && inner.hasSuffix("'")) {
                    output += String(inner.dropFirst().dropLast()) + "\n"
                } else {
                    let expr = NSExpression(format: inner)
                    if let val = expr.expressionValue(with: nil, context: nil) {
                        output += "\(val)\n"
                    } else {
                        output += "\(inner)\n"
                    }
                }
            } else {
                return CommandResult(
                    exitCode: 1,
                    stdout: output,
                    stderr: "python3 (lite): unsupported statement '\(line)'. Link Python.xcframework for full CPython.\n"
                )
            }
        }
        return CommandResult(stdout: output)
    }
}

public struct SshKeygenCommand: TerminalCommand {
    public let name = "ssh-keygen"
    public let summary = "Generate and manage local SSH keys in ~/.ssh"
    public let usage = "ssh-keygen [-t ed25519|rsa]"

    public init() {}

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable("ssh-keygen") else {
            return CommandResult(exitCode: 127, stderr: "ssh-keygen: not installed. Run 'pkg install openssh'\n")
        }
        let sshDir = context.fileSystem.homeURL.appendingPathComponent(".ssh", isDirectory: true)
        try context.fileSystem.createDirectory(at: sshDir, intermediates: true)
        let privURL = sshDir.appendingPathComponent("id_ed25519")
        let pubURL = sshDir.appendingPathComponent("id_ed25519.pub")
        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        try context.fileSystem.writeText("-----BEGIN OPENSSH PRIVATE KEY-----\n\(token)\n-----END OPENSSH PRIVATE KEY-----\n", to: privURL)
        try context.fileSystem.setPermissions("600", at: privURL)
        try context.fileSystem.writeText("ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI\(token.prefix(24)) mobile@iPhone\n", to: pubURL)
        return CommandResult(stdout: "Generated key pair in ~/.ssh/id_ed25519 and ~/.ssh/id_ed25519.pub\n")
    }
}

public struct EditorCommand: TerminalCommand {
    public let name: String
    public let summary: String
    public var usage: String { "\(name) <file>" }

    public init(name: String, summary: String) {
        self.name = name
        self.summary = summary
    }

    public func execute(args: [String], stdin: String, context: CommandContext) async throws -> CommandResult {
        guard context.packageManager.isBinaryAvailable(name) else {
            return CommandResult(exitCode: 127, stderr: "\(name): not installed. Run 'pkg install \(name == "vi" ? "vim" : name)'\n")
        }
        guard let target = args.first else {
            return CommandResult(exitCode: 1, stderr: "usage: \(usage)\n")
        }
        let url = context.fileSystem.resolveURL(target, currentDirectory: context.currentDirectory)
        if !context.fileSystem.exists(at: url) {
            try context.fileSystem.touch(at: url)
        }
        if let opener = context.onOpenEditor {
            DispatchQueue.main.async { opener(url) }
            return CommandResult(stdout: "Opening \(target) in iTerm Editor...\n")
        }
        return CommandResult(stdout: "Ready to edit \(target)\n")
    }
}
