import XCTest
@testable import AppCore
@testable import SettingsManager
@testable import FileSystem
@testable import ShellInterpreter
@testable import PackageManager
@testable import CommandRegistry
@testable import TerminalEngine

final class iTermCoreTests: XCTestCase {
    private var tempRoot: URL!
    private var fs: SandboxFileSystem!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("iterm-test-\(UUID().uuidString)", isDirectory: true)
        fs = SandboxFileSystem(rootURL: tempRoot)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempRoot)
        super.tearDown()
    }

    func testSandboxFileOperations() throws {
        let dir = fs.resolveURL("~/Projects/demo", currentDirectory: fs.homeURL)
        try fs.createDirectory(at: dir, intermediates: true)
        XCTAssertTrue(fs.isDirectory(at: dir))

        let file = dir.appendingPathComponent("hello.txt")
        try fs.writeText("Hello iTerm\n", to: file)
        XCTAssertEqual(try fs.readText(at: file), "Hello iTerm\n")

        try fs.setPermissions("755", at: file)
        let entry = try fs.entry(at: file)
        XCTAssertEqual(entry.permissions, 0o755)

        let moved = dir.appendingPathComponent("moved.txt")
        try fs.moveItem(from: file, to: moved)
        XCTAssertFalse(fs.exists(at: file))
        XCTAssertTrue(fs.exists(at: moved))
    }

    func testShellParserPipelinesAndRedirections() throws {
        let env = ["USER": "mobile", "HOME": fs.homeURL.path]
        let items = try ShellParser.parse(
            "echo \"hello $USER\" | grep hello > out.txt && ls -la",
            environment: env,
            fileSystem: fs,
            currentDirectory: fs.homeURL
        )

        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].pipeline.commands.count, 2)
        XCTAssertEqual(items[0].pipeline.commands[0].name, "echo")
        XCTAssertEqual(items[0].pipeline.commands[0].arguments, ["hello mobile"])
        XCTAssertEqual(items[0].pipeline.commands[1].name, "grep")
        XCTAssertEqual(items[0].pipeline.commands[1].redirections.first?.target, "out.txt")
        XCTAssertEqual(items[0].nextOperator, .and)
        XCTAssertEqual(items[1].pipeline.commands[0].name, "ls")
    }

    func testANSIParserColorsAndStyles() {
        let parser = ANSIParser()
        let (lines, shouldClear) = parser.parse("\u{001B}[1;32mOK\u{001B}[0m plain\n")
        XCTAssertFalse(shouldClear)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].plainText, "OK plain")
        XCTAssertTrue(lines[0].spans[0].attributes.isBold)
        XCTAssertEqual(lines[0].spans[0].attributes.foreground, .indexed(2))
        XCTAssertFalse(lines[0].spans[1].attributes.isBold)
    }

    func testPackageManagerInstallAndUninstall() throws {
        let pm = PackageManager(fileSystem: fs)
        XCTAssertFalse(pm.isInstalled("nodejs"))

        _ = try pm.install("nodejs")
        XCTAssertTrue(pm.isInstalled("nodejs"))
        XCTAssertTrue(pm.isBinaryAvailable("node"))

        _ = try pm.uninstall("nodejs")
        XCTAssertFalse(pm.isInstalled("nodejs"))
        XCTAssertFalse(pm.isBinaryAvailable("node"))
    }

    @MainActor
    func testTerminalEngineBuiltInCommands() async throws {
        let pm = PackageManager(fileSystem: fs)
        let settings = SettingsManager(defaults: UserDefaults(suiteName: "iterm.test.\(UUID().uuidString)")!)
        let engine = TerminalEngine(
            fileSystem: fs,
            registry: CommandRegistry.shared,
            packageManager: pm,
            settings: settings
        )

        engine.execute("mkdir -p work && cd work && echo 'iterm' > test.txt && cat test.txt")
        try await Task.sleep(nanoseconds: 250_000_000)

        XCTAssertEqual(engine.promptDisplayPath, "~/work")
        XCTAssertTrue(engine.copyAllOutput().contains("iterm"))
    }
}
