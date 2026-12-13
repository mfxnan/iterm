import Foundation
import AppCore

/// Represents a complete terminal color theme inspired by macOS Terminal and classic palettes.
public struct TerminalTheme: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let name: String
    public let isDark: Bool
    public let background: TerminalRGB
    public let headerBackground: TerminalRGB
    public let foreground: TerminalRGB
    public let cursor: TerminalRGB
    public let selection: TerminalRGB
    public let promptUser: TerminalRGB
    public let promptPath: TerminalRGB
    public let promptSymbol: TerminalRGB
    public let ansiPalette: [TerminalRGB] // 16 ANSI colors (0-7 normal, 8-15 bright)

    public init(
        id: String,
        name: String,
        isDark: Bool,
        background: TerminalRGB,
        headerBackground: TerminalRGB,
        foreground: TerminalRGB,
        cursor: TerminalRGB,
        selection: TerminalRGB,
        promptUser: TerminalRGB,
        promptPath: TerminalRGB,
        promptSymbol: TerminalRGB,
        ansiPalette: [TerminalRGB]
    ) {
        self.id = id
        self.name = name
        self.isDark = isDark
        self.background = background
        self.headerBackground = headerBackground
        self.foreground = foreground
        self.cursor = cursor
        self.selection = selection
        self.promptUser = promptUser
        self.promptPath = promptPath
        self.promptSymbol = promptSymbol
        self.ansiPalette = ansiPalette
    }

    /// Resolves an ANSI color to a concrete RGB value under this theme.
    public func resolve(_ color: ANSIColor, isForeground: Bool) -> TerminalRGB {
        switch color {
        case .default:
            return isForeground ? foreground : background
        case .rgb(let rgb):
            return rgb
        case .indexed(let index):
            let idx = Int(index)
            if idx < 16 {
                return ansiPalette[idx]
            } else if idx < 232 {
                // 6x6x6 color cube
                let c = idx - 16
                let r = c / 36
                let g = (c % 36) / 6
                let b = c % 6
                let map: [UInt8] = [0, 95, 135, 175, 215, 255]
                return TerminalRGB(red: map[r], green: map[g], blue: map[b])
            } else {
                // 24-step grayscale ramp
                let gray = UInt8(8 + (idx - 232) * 10)
                return TerminalRGB(red: gray, green: gray, blue: gray)
            }
        }
    }
}

public extension TerminalTheme {
    static let pureBlack = TerminalTheme(
        id: "pure-black",
        name: "iTerm Pure Black",
        isDark: true,
        background: TerminalRGB(hex: 0x000000),
        headerBackground: TerminalRGB(hex: 0x161618),
        foreground: TerminalRGB(hex: 0xF2F2F7),
        cursor: TerminalRGB(hex: 0x30D158),
        selection: TerminalRGB(hex: 0x264F78),
        promptUser: TerminalRGB(hex: 0x30D158),
        promptPath: TerminalRGB(hex: 0x64D2FF),
        promptSymbol: TerminalRGB(hex: 0xFFD60A),
        ansiPalette: [
            TerminalRGB(hex: 0x1C1C1E), // 0 Black
            TerminalRGB(hex: 0xFF453A), // 1 Red
            TerminalRGB(hex: 0x30D158), // 2 Green
            TerminalRGB(hex: 0xFFD60A), // 3 Yellow
            TerminalRGB(hex: 0x0A84FF), // 4 Blue
            TerminalRGB(hex: 0xBF5AF2), // 5 Magenta
            TerminalRGB(hex: 0x64D2FF), // 6 Cyan
            TerminalRGB(hex: 0xE5E5EA), // 7 White
            TerminalRGB(hex: 0x636366), // 8 Bright Black
            TerminalRGB(hex: 0xFF6961), // 9 Bright Red
            TerminalRGB(hex: 0x5DE27B), // 10 Bright Green
            TerminalRGB(hex: 0xFFE66D), // 11 Bright Yellow
            TerminalRGB(hex: 0x5AC8FA), // 12 Bright Blue
            TerminalRGB(hex: 0xDA8FFF), // 13 Bright Magenta
            TerminalRGB(hex: 0x8CE0FF), // 14 Bright Cyan
            TerminalRGB(hex: 0xFFFFFF)  // 15 Bright White
        ]
    )

    static let macOSDark = TerminalTheme(
        id: "macos-dark",
        name: "macOS Terminal Dark",
        isDark: true,
        background: TerminalRGB(hex: 0x121214),
        headerBackground: TerminalRGB(hex: 0x242426),
        foreground: TerminalRGB(hex: 0xEBEBF5),
        cursor: TerminalRGB(hex: 0xA8A8B3),
        selection: TerminalRGB(hex: 0x3A3D41),
        promptUser: TerminalRGB(hex: 0x34C759),
        promptPath: TerminalRGB(hex: 0x5AC8FA),
        promptSymbol: TerminalRGB(hex: 0xEBEBF5),
        ansiPalette: pureBlack.ansiPalette
    )

    static let dracula = TerminalTheme(
        id: "dracula",
        name: "Dracula",
        isDark: true,
        background: TerminalRGB(hex: 0x0B0C10),
        headerBackground: TerminalRGB(hex: 0x1E1F29),
        foreground: TerminalRGB(hex: 0xF8F8F2),
        cursor: TerminalRGB(hex: 0xFF79C6),
        selection: TerminalRGB(hex: 0x44475A),
        promptUser: TerminalRGB(hex: 0x50FA7B),
        promptPath: TerminalRGB(hex: 0x8BE9FD),
        promptSymbol: TerminalRGB(hex: 0xFF79C6),
        ansiPalette: [
            TerminalRGB(hex: 0x21222C),
            TerminalRGB(hex: 0xFF5555),
            TerminalRGB(hex: 0x50FA7B),
            TerminalRGB(hex: 0xF1FA8C),
            TerminalRGB(hex: 0xBD93F9),
            TerminalRGB(hex: 0xFF79C6),
            TerminalRGB(hex: 0x8BE9FD),
            TerminalRGB(hex: 0xF8F8F2),
            TerminalRGB(hex: 0x6272A4),
            TerminalRGB(hex: 0xFF6E6E),
            TerminalRGB(hex: 0x69FF94),
            TerminalRGB(hex: 0xFFFFA5),
            TerminalRGB(hex: 0xD6ACFF),
            TerminalRGB(hex: 0xFF92DF),
            TerminalRGB(hex: 0xA4FFFF),
            TerminalRGB(hex: 0xFFFFFF)
        ]
    )

    static let oneDark = TerminalTheme(
        id: "one-dark",
        name: "One Dark",
        isDark: true,
        background: TerminalRGB(hex: 0x0D0F12),
        headerBackground: TerminalRGB(hex: 0x21252B),
        foreground: TerminalRGB(hex: 0xABB2BF),
        cursor: TerminalRGB(hex: 0x528BFF),
        selection: TerminalRGB(hex: 0x3E4451),
        promptUser: TerminalRGB(hex: 0x98C379),
        promptPath: TerminalRGB(hex: 0x61AFEF),
        promptSymbol: TerminalRGB(hex: 0xE5C07B),
        ansiPalette: [
            TerminalRGB(hex: 0x282C34),
            TerminalRGB(hex: 0xE06C75),
            TerminalRGB(hex: 0x98C379),
            TerminalRGB(hex: 0xE5C07B),
            TerminalRGB(hex: 0x61AFEF),
            TerminalRGB(hex: 0xC678DD),
            TerminalRGB(hex: 0x56B6C2),
            TerminalRGB(hex: 0xABB2BF),
            TerminalRGB(hex: 0x5C6370),
            TerminalRGB(hex: 0xE06C75),
            TerminalRGB(hex: 0x98C379),
            TerminalRGB(hex: 0xE5C07B),
            TerminalRGB(hex: 0x61AFEF),
            TerminalRGB(hex: 0xC678DD),
            TerminalRGB(hex: 0x56B6C2),
            TerminalRGB(hex: 0xFFFFFF)
        ]
    )

    static let macOSLight = TerminalTheme(
        id: "macos-light",
        name: "macOS Terminal Light",
        isDark: false,
        background: TerminalRGB(hex: 0xFFFFFF),
        headerBackground: TerminalRGB(hex: 0xF2F2F7),
        foreground: TerminalRGB(hex: 0x1C1C1E),
        cursor: TerminalRGB(hex: 0x1C1C1E),
        selection: TerminalRGB(hex: 0xB3D7FF),
        promptUser: TerminalRGB(hex: 0x1B873F),
        promptPath: TerminalRGB(hex: 0x0066CC),
        promptSymbol: TerminalRGB(hex: 0xAF52DE),
        ansiPalette: [
            TerminalRGB(hex: 0x000000),
            TerminalRGB(hex: 0xC91B00),
            TerminalRGB(hex: 0x00A600),
            TerminalRGB(hex: 0x999900),
            TerminalRGB(hex: 0x0000B2),
            TerminalRGB(hex: 0xB200B2),
            TerminalRGB(hex: 0x00A6B2),
            TerminalRGB(hex: 0xBFBFBF),
            TerminalRGB(hex: 0x666666),
            TerminalRGB(hex: 0xE50000),
            TerminalRGB(hex: 0x00D900),
            TerminalRGB(hex: 0xE5E500),
            TerminalRGB(hex: 0x0000FF),
            TerminalRGB(hex: 0xE500E5),
            TerminalRGB(hex: 0x00E5E5),
            TerminalRGB(hex: 0xE5E5E5)
        ]
    )

    static let allThemes: [TerminalTheme] = [
        .pureBlack,
        .macOSDark,
        .dracula,
        .oneDark,
        .macOSLight
    ]

    static func byID(_ id: String) -> TerminalTheme {
        allThemes.first { $0.id == id } ?? .pureBlack
    }
}
