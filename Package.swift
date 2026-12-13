// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "iTerm",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "AppCore", targets: ["AppCore"]),
        .library(name: "SettingsManager", targets: ["SettingsManager"]),
        .library(name: "FileSystem", targets: ["FileSystem"]),
        .library(name: "ShellInterpreter", targets: ["ShellInterpreter"]),
        .library(name: "PackageManager", targets: ["PackageManager"]),
        .library(name: "CommandRegistry", targets: ["CommandRegistry"]),
        .library(name: "TerminalEngine", targets: ["TerminalEngine"]),
        .library(name: "SessionManager", targets: ["SessionManager"]),
        .library(name: "TerminalKeyboard", targets: ["TerminalKeyboard"]),
        .library(name: "TerminalUI", targets: ["TerminalUI"])
    ],
    targets: [
        .target(
            name: "AppCore",
            path: "Sources/AppCore"
        ),
        .target(
            name: "SettingsManager",
            dependencies: ["AppCore"],
            path: "Sources/SettingsManager"
        ),
        .target(
            name: "FileSystem",
            dependencies: ["AppCore"],
            path: "Sources/FileSystem"
        ),
        .target(
            name: "ShellInterpreter",
            dependencies: ["AppCore", "FileSystem"],
            path: "Sources/ShellInterpreter"
        ),
        .target(
            name: "PackageManager",
            dependencies: ["AppCore", "FileSystem"],
            path: "Sources/PackageManager"
        ),
        .target(
            name: "CommandRegistry",
            dependencies: [
                "AppCore",
                "FileSystem",
                "ShellInterpreter",
                "PackageManager",
                "SettingsManager"
            ],
            path: "Sources/CommandRegistry"
        ),
        .target(
            name: "TerminalEngine",
            dependencies: [
                "AppCore",
                "FileSystem",
                "ShellInterpreter",
                "CommandRegistry",
                "SettingsManager"
            ],
            path: "Sources/TerminalEngine"
        ),
        .target(
            name: "SessionManager",
            dependencies: [
                "AppCore",
                "FileSystem",
                "TerminalEngine",
                "SettingsManager",
                "PackageManager",
                "CommandRegistry"
            ],
            path: "Sources/SessionManager"
        ),
        .target(
            name: "TerminalKeyboard",
            dependencies: ["AppCore", "SettingsManager"],
            path: "Sources/TerminalKeyboard"
        ),
        .target(
            name: "TerminalUI",
            dependencies: [
                "AppCore",
                "TerminalEngine",
                "SessionManager",
                "SettingsManager",
                "TerminalKeyboard",
                "FileSystem"
            ],
            path: "Sources/TerminalUI"
        ),
        .testTarget(
            name: "iTermTests",
            dependencies: [
                "AppCore",
                "SettingsManager",
                "FileSystem",
                "ShellInterpreter",
                "PackageManager",
                "CommandRegistry",
                "TerminalEngine",
                "SessionManager"
            ],
            path: "Tests/iTermTests"
        )
    ]
)
