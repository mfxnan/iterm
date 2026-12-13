import SwiftUI
import AppCore
import SettingsManager

#if canImport(UIKit)
import UIKit
#endif

public enum TerminalKeyAction: Equatable, Sendable {
    case escape
    case tab
    case controlToggle
    case altToggle
    case character(String)
    case arrowUp
    case arrowDown
    case arrowLeft
    case arrowRight
    case ctrlShortcut(Character)
}

/// Custom iOS terminal accessory toolbar placed above the system keyboard.
public struct TerminalKeyboardToolbar: View {
    @ObservedObject var settings: SettingsManager
    @Binding var isCtrlActive: Bool
    @Binding var isAltActive: Bool
    public let onAction: (TerminalKeyAction) -> Void

    private let symbolKeys: [String] = ["/", "-", "_", "~", "|", "&", ";"]

    public init(
        settings: SettingsManager,
        isCtrlActive: Binding<Bool>,
        isAltActive: Binding<Bool>,
        onAction: @escaping (TerminalKeyAction) -> Void
    ) {
        self.settings = settings
        self._isCtrlActive = isCtrlActive
        self._isAltActive = isAltActive
        self.onAction = onAction
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                keyButton("ESC") { trigger(.escape) }
                keyButton("TAB") { trigger(.tab) }

                toggleButton("CTRL", isActive: isCtrlActive) {
                    isCtrlActive.toggle()
                    haptic()
                    onAction(.controlToggle)
                }

                toggleButton("ALT", isActive: isAltActive) {
                    isAltActive.toggle()
                    haptic()
                    onAction(.altToggle)
                }

                Divider()
                    .frame(height: 20)
                    .overlay(Color.white.opacity(0.18))

                // Quick Ctrl shortcuts for one-tap ergonomics on iPhone
                keyButton("^C", tint: Color(red: 1.0, green: 0.37, blue: 0.34)) {
                    trigger(.ctrlShortcut("c"))
                }
                keyButton("^D") { trigger(.ctrlShortcut("d")) }
                keyButton("^L") { trigger(.ctrlShortcut("l")) }

                Divider()
                    .frame(height: 20)
                    .overlay(Color.white.opacity(0.18))

                ForEach(symbolKeys, id: \.self) { sym in
                    keyButton(sym) { trigger(.character(sym)) }
                }

                Divider()
                    .frame(height: 20)
                    .overlay(Color.white.opacity(0.18))

                keyButton("↑") { trigger(.arrowUp) }
                keyButton("↓") { trigger(.arrowDown) }
                keyButton("←") { trigger(.arrowLeft) }
                keyButton("→") { trigger(.arrowRight) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(Color(white: 0.11))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 0.5)
        }
    }

    private func keyButton(_ label: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(tint)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(white: 0.22))
                )
        }
        .buttonStyle(.plain)
    }

    private func toggleButton(_ label: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(isActive ? .black : .white)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isActive ? Color(red: 0.19, green: 0.82, blue: 0.35) : Color(white: 0.22))
                )
        }
        .buttonStyle(.plain)
    }

    private func trigger(_ action: TerminalKeyAction) {
        haptic()
        onAction(action)
    }

    private func haptic() {
        guard settings.keyboardHaptics else { return }
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        #endif
    }
}
