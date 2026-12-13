import SwiftUI
import AppCore
import TerminalEngine
import SessionManager
import SettingsManager
import TerminalKeyboard

#if canImport(UIKit)
import UIKit
#endif

/// Main interactive terminal view with ANSI rendering, blinking cursor, syntax highlighting, and keyboard toolbar.
public struct TerminalView: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var settings: SettingsManager

    @State private var isCtrlActive = false
    @State private var isAltActive = false
    @State private var cursorVisible = true
    @State private var copiedBanner = false
    @FocusState private var isInputFocused: Bool

    public init(sessionManager: SessionManager, settings: SettingsManager) {
        self.sessionManager = sessionManager
        self.settings = settings
    }

    public var body: some View {
        let theme = settings.theme

        VStack(spacing: 0) {
            MacOSWindowHeader(
                sessionManager: sessionManager,
                settings: settings,
                onCopyAll: copyAllOutput,
                onClear: { sessionManager.activeSession?.engine.clear() }
            )

            if let session = sessionManager.activeSession {
                TerminalSessionContentView(
                    engine: session.engine,
                    settings: settings,
                    isCtrlActive: $isCtrlActive,
                    isAltActive: $isAltActive,
                    cursorVisible: cursorVisible,
                    isInputFocused: $isInputFocused
                )
            }

            if settings.keyboardToolbarEnabled {
                TerminalKeyboardToolbar(
                    settings: settings,
                    isCtrlActive: $isCtrlActive,
                    isAltActive: $isAltActive
                ) { action in
                    handleKeyboardAction(action)
                }
            }
        }
        .background(theme.background.swiftUIColor.ignoresSafeArea())
        .overlay(alignment: .top) {
            if copiedBanner {
                Text("Copied terminal output")
                    .font(.caption.monospaced().bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 56)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 530_000_000)
                if settings.cursorBlinking {
                    cursorVisible.toggle()
                } else {
                    cursorVisible = true
                }
            }
        }
        .onAppear {
            isInputFocused = true
        }
    }

    private func copyAllOutput() {
        guard let text = sessionManager.activeSession?.engine.copyAllOutput() else { return }
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
        withAnimation(.easeInOut(duration: 0.2)) {
            copiedBanner = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeInOut(duration: 0.2)) {
                copiedBanner = false
            }
        }
    }

    private func handleKeyboardAction(_ action: TerminalKeyAction) {
        guard let engine = sessionManager.activeSession?.engine else { return }

        switch action {
        case .escape:
            isCtrlActive = false
            isAltActive = false
        case .tab:
            engine.autoComplete()
        case .controlToggle, .altToggle:
            break
        case .arrowUp:
            engine.navigateHistory(up: true)
        case .arrowDown:
            engine.navigateHistory(up: false)
        case .arrowLeft, .arrowRight:
            break
        case .ctrlShortcut(let ch):
            applyCtrlShortcut(ch, engine: engine)
            isCtrlActive = false
        case .character(let char):
            if isCtrlActive, let first = char.lowercased().first {
                applyCtrlShortcut(first, engine: engine)
                isCtrlActive = false
            } else {
                engine.commandInput.append(char)
            }
        }
    }

    private func applyCtrlShortcut(_ ch: Character, engine: TerminalEngine) {
        switch ch {
        case "c":
            engine.interrupt()
        case "d":
            engine.handleEOF()
        case "l":
            engine.clear()
        case "u":
            engine.commandInput = ""
        case "a", "e", "k":
            break
        default:
            break
        }
    }
}

private struct TerminalSessionContentView: View {
    @ObservedObject var engine: TerminalEngine
    @ObservedObject var settings: SettingsManager
    @Binding var isCtrlActive: Bool
    @Binding var isAltActive: Bool
    let cursorVisible: Bool
    var isInputFocused: FocusState<Bool>.Binding

    var body: some View {
        let theme = settings.theme
        let font = settings.fontFamily.swiftUIFont(size: settings.fontSize)

        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(engine.lines) { line in
                        renderLine(line, theme: theme)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Active interactive prompt & command line
                    activePromptRow(theme: theme, font: font)
                        .id("BOTTOM_PROMPT")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isInputFocused.wrappedValue = true
            }
            .onChange(of: engine.lines.count) { _ in
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo("BOTTOM_PROMPT", anchor: .bottom)
                }
            }
            .onChange(of: engine.commandInput) { newVal in
                if isCtrlActive, let last = newVal.last {
                    let lower = Character(last.lowercased())
                    if ["c", "d", "l", "u"].contains(lower) {
                        engine.commandInput = String(newVal.dropLast())
                        switch lower {
                        case "c": engine.interrupt()
                        case "d": engine.handleEOF()
                        case "l": engine.clear()
                        case "u": engine.commandInput = ""
                        default: break
                        }
                        isCtrlActive = false
                    }
                }
            }
        }
    }

    private func activePromptRow(theme: TerminalTheme, font: Font) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(engine.promptUserHost)
                .font(settings.fontFamily.swiftUIFont(size: settings.fontSize, weight: .bold))
                .foregroundColor(theme.promptUser.swiftUIColor)
            Text(":")
                .font(font)
                .foregroundColor(theme.foreground.swiftUIColor)
            Text(engine.promptDisplayPath)
                .font(settings.fontFamily.swiftUIFont(size: settings.fontSize, weight: .bold))
                .foregroundColor(theme.promptPath.swiftUIColor)
            Text("$ ")
                .font(font)
                .foregroundColor(theme.promptSymbol.swiftUIColor)

            ZStack(alignment: .leading) {
                // Syntax-highlighted overlay + blinking cursor
                HStack(spacing: 0) {
                    Text(highlightedInput(engine.commandInput, theme: theme))
                        .font(font)
                    cursorView(theme: theme)
                }

                // Transparent TextField capturing native iOS keyboard input
                TextField("", text: $engine.commandInput)
                    .font(font)
                    .foregroundColor(.clear)
                    .accentColor(.clear)
                    .autocorrectionDisabled(true)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.asciiCapable)
                    .submitLabel(.return)
                    #endif
                    .focused(isInputFocused)
                    .onSubmit {
                        engine.submitCurrentCommand()
                        isInputFocused.wrappedValue = true
                    }
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func cursorView(theme: TerminalTheme) -> some View {
        let color = theme.cursor.swiftUIColor.opacity(cursorVisible ? 0.95 : 0.0)
        switch settings.cursorStyle {
        case .block:
            Rectangle()
                .fill(color)
                .frame(width: settings.fontSize * 0.58, height: settings.fontSize * 1.15)
        case .underline:
            VStack {
                Spacer()
                Rectangle()
                    .fill(color)
                    .frame(width: settings.fontSize * 0.58, height: 2)
            }
            .frame(height: settings.fontSize * 1.15)
        case .bar:
            Rectangle()
                .fill(color)
                .frame(width: 2, height: settings.fontSize * 1.15)
        }
    }

    private func highlightedInput(_ input: String, theme: TerminalTheme) -> AttributedString {
        guard settings.syntaxHighlighting, !input.isEmpty else {
            var attr = AttributedString(input)
            attr.foregroundColor = theme.foreground.swiftUIColor
            return attr
        }

        var result = AttributedString()
        let parts = input.split(separator: " ", omittingEmptySubsequences: false)
        for (idx, part) in parts.enumerated() {
            if idx > 0 {
                result.append(AttributedString(" "))
            }
            let str = String(part)
            var seg = AttributedString(str)
            if idx == 0 {
                seg.foregroundColor = theme.ansiPalette[2].swiftUIColor // Green command
            } else if str.hasPrefix("-") {
                seg.foregroundColor = theme.ansiPalette[3].swiftUIColor // Yellow flags
            } else if str.hasPrefix("\"") || str.hasPrefix("'") {
                seg.foregroundColor = theme.ansiPalette[5].swiftUIColor // Magenta strings
            } else if ["|", "&&", "||", ";", ">", ">>", "<"].contains(str) {
                seg.foregroundColor = theme.ansiPalette[6].swiftUIColor // Cyan operators
            } else {
                seg.foregroundColor = theme.foreground.swiftUIColor
            }
            result.append(seg)
        }
        return result
    }

    private func renderLine(_ line: TerminalLine, theme: TerminalTheme) -> Text {
        if line.spans.isEmpty {
            return Text(" ")
                .font(settings.fontFamily.swiftUIFont(size: settings.fontSize))
        }
        return line.spans.reduce(Text("")) { acc, span in
            let fg = span.attributes.isInverse
                ? theme.resolve(span.attributes.background, isForeground: false).swiftUIColor
                : theme.resolve(span.attributes.foreground, isForeground: true).swiftUIColor
            let opacity = span.attributes.isDim ? 0.6 : 1.0
            let weight: Font.Weight = span.attributes.isBold ? .bold : .regular
            let font = settings.fontFamily.swiftUIFont(
                size: settings.fontSize,
                weight: weight,
                italic: span.attributes.isItalic
            )
            var t = Text(span.text)
                .font(font)
                .foregroundColor(fg.opacity(opacity))
            if span.attributes.isUnderline {
                t = t.underline()
            }
            if span.attributes.isStrikethrough {
                t = t.strikethrough()
            }
            return acc + t
        }
    }
}
