import SwiftUI
import AppCore
import SettingsManager
import SessionManager

struct SettingsView: View {
    @ObservedObject var settings: SettingsManager
    @ObservedObject var sessionManager: SessionManager
    @State private var showResetConfirmation = false
    @State private var historyClearedNotice = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance & Theme") {
                    Picker("Appearance Mode", selection: $settings.appearanceMode) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }

                    Picker("Terminal Theme", selection: $settings.themeID) {
                        ForEach(TerminalTheme.allThemes) { theme in
                            Text(theme.name).tag(theme.id)
                        }
                    }

                    Toggle("Syntax Highlighting", isOn: $settings.syntaxHighlighting)
                }

                Section("Typography & Cursor") {
                    Picker("Font Family", selection: $settings.fontFamily) {
                        ForEach(TerminalFontFamily.allCases) { family in
                            Text(family.rawValue).tag(family)
                        }
                    }

                    HStack {
                        Text("Font Size: \(Int(settings.fontSize)) pt")
                        Spacer()
                        Stepper("", value: $settings.fontSize, in: 10...24, step: 1)
                            .labelsHidden()
                    }

                    Picker("Cursor Style", selection: $settings.cursorStyle) {
                        ForEach(CursorStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }

                    Toggle("Blinking Cursor", isOn: $settings.cursorBlinking)
                }

                Section("Shell & Terminal") {
                    Picker("Default Shell", selection: $settings.defaultShell) {
                        ForEach(ShellProfile.allCases) { shell in
                            Text(shell.displayName).tag(shell)
                        }
                    }

                    Picker("Scrollback Limit", selection: $settings.scrollbackLimit) {
                        Text("500 lines").tag(500)
                        Text("1,000 lines").tag(1000)
                        Text("2,000 lines").tag(2000)
                        Text("5,000 lines").tag(5000)
                        Text("10,000 lines").tag(10000)
                    }
                }

                Section("Terminal Keyboard") {
                    Toggle("Show Terminal Toolbar", isOn: $settings.keyboardToolbarEnabled)
                    Toggle("Haptic Feedback", isOn: $settings.keyboardHaptics)
                    Toggle("Sticky CTRL / ALT", isOn: $settings.stickyModifiers)
                }

                Section("Command History") {
                    Picker("History Limit", selection: $settings.historyLimit) {
                        Text("200 commands").tag(200)
                        Text("500 commands").tag(500)
                        Text("1,000 commands").tag(1000)
                        Text("2,500 commands").tag(2500)
                    }

                    Button(role: .destructive) {
                        settings.clearPersistedHistory()
                        historyClearedNotice = true
                    } label: {
                        Text(historyClearedNotice ? "History Cleared" : "Clear Command History")
                    }
                }

                Section("About \(AppIdentity.displayName)") {
                    LabeledContent("Application", value: AppIdentity.appName)
                    LabeledContent("Tagline", value: AppIdentity.tagline)
                    LabeledContent("Bundle ID", value: AppIdentity.bundleIdentifier)
                    LabeledContent("Version", value: "\(AppIdentity.version) (\(AppIdentity.build))")

                    Button("Reset All Settings", role: .destructive) {
                        showResetConfirmation = true
                    }
                }
            }
            .navigationTitle("Settings")
            .alert("Reset Settings?", isPresented: $showResetConfirmation) {
                Button("Reset", role: .destructive) {
                    settings.resetToDefaults()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This restores all iTerm appearance, font, shell, and keyboard settings to their defaults.")
            }
        }
    }
}
