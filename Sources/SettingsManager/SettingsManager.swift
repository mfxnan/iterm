import Foundation
import Combine
import AppCore

public enum AppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case dark = "Dark"
    case light = "Light"
    case system = "System"

    public var id: String { rawValue }
}

public enum TerminalFontFamily: String, CaseIterable, Identifiable, Codable, Sendable {
    case sfMono = "SF Mono"
    case menlo = "Menlo"
    case courierNew = "Courier New"

    public var id: String { rawValue }
}

public enum CursorStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case block = "Block"
    case underline = "Underline"
    case bar = "Bar"

    public var id: String { rawValue }
}

public enum ShellProfile: String, CaseIterable, Identifiable, Codable, Sendable {
    case itermSh = "iterm-sh"
    case zshCompat = "zsh"
    case bashCompat = "bash"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .itermSh: return "iTerm Shell (iterm-sh)"
        case .zshCompat: return "Zsh Compatible (zsh)"
        case .bashCompat: return "Bash Compatible (bash)"
        }
    }
}

/// Persistent settings store for iTerm.
public final class SettingsManager: ObservableObject, @unchecked Sendable {
    public static let shared = SettingsManager()

    private let defaults: UserDefaults

    private enum Keys {
        static let appearanceMode = "iterm.appearanceMode"
        static let fontSize = "iterm.fontSize"
        static let fontFamily = "iterm.fontFamily"
        static let themeID = "iterm.themeID"
        static let cursorStyle = "iterm.cursorStyle"
        static let cursorBlinking = "iterm.cursorBlinking"
        static let defaultShell = "iterm.defaultShell"
        static let keyboardToolbarEnabled = "iterm.keyboardToolbarEnabled"
        static let keyboardHaptics = "iterm.keyboardHaptics"
        static let stickyModifiers = "iterm.stickyModifiers"
        static let historyLimit = "iterm.historyLimit"
        static let scrollbackLimit = "iterm.scrollbackLimit"
        static let syntaxHighlighting = "iterm.syntaxHighlighting"
        static let commandHistory = "iterm.commandHistory"
    }

    @Published public var appearanceMode: AppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: Keys.appearanceMode)
            if appearanceMode == .light && theme.isDark {
                themeID = TerminalTheme.macOSLight.id
            } else if appearanceMode == .dark && !theme.isDark {
                themeID = TerminalTheme.pureBlack.id
            }
        }
    }

    @Published public var fontSize: Double {
        didSet { defaults.set(fontSize, forKey: Keys.fontSize) }
    }

    @Published public var fontFamily: TerminalFontFamily {
        didSet { defaults.set(fontFamily.rawValue, forKey: Keys.fontFamily) }
    }

    @Published public var themeID: String {
        didSet { defaults.set(themeID, forKey: Keys.themeID) }
    }

    @Published public var cursorStyle: CursorStyle {
        didSet { defaults.set(cursorStyle.rawValue, forKey: Keys.cursorStyle) }
    }

    @Published public var cursorBlinking: Bool {
        didSet { defaults.set(cursorBlinking, forKey: Keys.cursorBlinking) }
    }

    @Published public var defaultShell: ShellProfile {
        didSet { defaults.set(defaultShell.rawValue, forKey: Keys.defaultShell) }
    }

    @Published public var keyboardToolbarEnabled: Bool {
        didSet { defaults.set(keyboardToolbarEnabled, forKey: Keys.keyboardToolbarEnabled) }
    }

    @Published public var keyboardHaptics: Bool {
        didSet { defaults.set(keyboardHaptics, forKey: Keys.keyboardHaptics) }
    }

    @Published public var stickyModifiers: Bool {
        didSet { defaults.set(stickyModifiers, forKey: Keys.stickyModifiers) }
    }

    @Published public var historyLimit: Int {
        didSet { defaults.set(historyLimit, forKey: Keys.historyLimit) }
    }

    @Published public var scrollbackLimit: Int {
        didSet { defaults.set(scrollbackLimit, forKey: Keys.scrollbackLimit) }
    }

    @Published public var syntaxHighlighting: Bool {
        didSet { defaults.set(syntaxHighlighting, forKey: Keys.syntaxHighlighting) }
    }

    public var theme: TerminalTheme {
        TerminalTheme.byID(themeID)
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let modeRaw = defaults.string(forKey: Keys.appearanceMode) ?? AppearanceMode.dark.rawValue
        self.appearanceMode = AppearanceMode(rawValue: modeRaw) ?? .dark

        let savedSize = defaults.double(forKey: Keys.fontSize)
        self.fontSize = savedSize > 0 ? savedSize : 13.0

        let fontRaw = defaults.string(forKey: Keys.fontFamily) ?? TerminalFontFamily.sfMono.rawValue
        self.fontFamily = TerminalFontFamily(rawValue: fontRaw) ?? .sfMono

        self.themeID = defaults.string(forKey: Keys.themeID) ?? TerminalTheme.pureBlack.id

        let cursorRaw = defaults.string(forKey: Keys.cursorStyle) ?? CursorStyle.block.rawValue
        self.cursorStyle = CursorStyle(rawValue: cursorRaw) ?? .block

        self.cursorBlinking = defaults.object(forKey: Keys.cursorBlinking) as? Bool ?? true

        let shellRaw = defaults.string(forKey: Keys.defaultShell) ?? ShellProfile.itermSh.rawValue
        self.defaultShell = ShellProfile(rawValue: shellRaw) ?? .itermSh

        self.keyboardToolbarEnabled = defaults.object(forKey: Keys.keyboardToolbarEnabled) as? Bool ?? true
        self.keyboardHaptics = defaults.object(forKey: Keys.keyboardHaptics) as? Bool ?? true
        self.stickyModifiers = defaults.object(forKey: Keys.stickyModifiers) as? Bool ?? true

        let savedHistory = defaults.integer(forKey: Keys.historyLimit)
        self.historyLimit = savedHistory > 0 ? savedHistory : 500

        let savedScrollback = defaults.integer(forKey: Keys.scrollbackLimit)
        self.scrollbackLimit = savedScrollback > 0 ? savedScrollback : 2000

        self.syntaxHighlighting = defaults.object(forKey: Keys.syntaxHighlighting) as? Bool ?? true
    }

    public func loadPersistedHistory() -> [String] {
        defaults.stringArray(forKey: Keys.commandHistory) ?? []
    }

    public func savePersistedHistory(_ history: [String]) {
        let trimmed = Array(history.suffix(historyLimit))
        defaults.set(trimmed, forKey: Keys.commandHistory)
    }

    public func clearPersistedHistory() {
        defaults.removeObject(forKey: Keys.commandHistory)
    }

    public func resetToDefaults() {
        appearanceMode = .dark
        fontSize = 13.0
        fontFamily = .sfMono
        themeID = TerminalTheme.pureBlack.id
        cursorStyle = .block
        cursorBlinking = true
        defaultShell = .itermSh
        keyboardToolbarEnabled = true
        keyboardHaptics = true
        stickyModifiers = true
        historyLimit = 500
        scrollbackLimit = 2000
        syntaxHighlighting = true
    }
}
