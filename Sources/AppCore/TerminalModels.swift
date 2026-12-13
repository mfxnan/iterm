import Foundation

/// Represents an RGB color for terminal ANSI rendering.
public struct TerminalRGB: Equatable, Hashable, Codable, Sendable {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(hex: UInt32) {
        self.red = UInt8((hex >> 16) & 0xFF)
        self.green = UInt8((hex >> 8) & 0xFF)
        self.blue = UInt8(hex & 0xFF)
    }
}

/// Terminal color specification supporting default, 16-color, 256-color, and 24-bit truecolor.
public enum ANSIColor: Equatable, Hashable, Codable, Sendable {
    case `default`
    case indexed(UInt8)
    case rgb(TerminalRGB)
}

/// Text attributes parsed from ANSI SGR escape sequences.
public struct TextAttributes: Equatable, Hashable, Codable, Sendable {
    public var foreground: ANSIColor
    public var background: ANSIColor
    public var isBold: Bool
    public var isDim: Bool
    public var isItalic: Bool
    public var isUnderline: Bool
    public var isInverse: Bool
    public var isStrikethrough: Bool

    public static let `default` = TextAttributes(
        foreground: .default,
        background: .default,
        isBold: false,
        isDim: false,
        isItalic: false,
        isUnderline: false,
        isInverse: false,
        isStrikethrough: false
    )

    public init(
        foreground: ANSIColor = .default,
        background: ANSIColor = .default,
        isBold: Bool = false,
        isDim: Bool = false,
        isItalic: Bool = false,
        isUnderline: Bool = false,
        isInverse: Bool = false,
        isStrikethrough: Bool = false
    ) {
        self.foreground = foreground
        self.background = background
        self.isBold = isBold
        self.isDim = isDim
        self.isItalic = isItalic
        self.isUnderline = isUnderline
        self.isInverse = isInverse
        self.isStrikethrough = isStrikethrough
    }
}

/// A styled span of text on a terminal line.
public struct TerminalSpan: Equatable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var text: String
    public var attributes: TextAttributes

    public init(id: UUID = UUID(), text: String, attributes: TextAttributes = .default) {
        self.id = id
        self.text = text
        self.attributes = attributes
    }
}

/// A single rendered line in the terminal scrollback buffer.
public struct TerminalLine: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var spans: [TerminalSpan]

    public var plainText: String {
        spans.map(\.text).joined()
    }

    public init(id: UUID = UUID(), spans: [TerminalSpan] = []) {
        self.id = id
        self.spans = spans
    }

    public init(text: String, attributes: TextAttributes = .default) {
        self.id = UUID()
        self.spans = text.isEmpty ? [] : [TerminalSpan(text: text, attributes: attributes)]
    }
}
