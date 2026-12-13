import SwiftUI
import AppCore
import SessionManager
import SettingsManager

/// macOS Terminal-inspired window header with traffic lights, title, and tab bar.
public struct MacOSWindowHeader: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var settings: SettingsManager
    public let onCopyAll: () -> Void
    public let onClear: () -> Void

    public init(
        sessionManager: SessionManager,
        settings: SettingsManager,
        onCopyAll: @escaping () -> Void,
        onClear: @escaping () -> Void
    ) {
        self.sessionManager = sessionManager
        self.settings = settings
        self.onCopyAll = onCopyAll
        self.onClear = onClear
    }

    public var body: some View {
        let theme = settings.theme

        VStack(spacing: 0) {
            // Top macOS title bar
            HStack(spacing: 10) {
                // Three decorative traffic light buttons
                HStack(spacing: 7) {
                    Circle()
                        .fill(Color(red: 1.0, green: 0.37, blue: 0.34))
                        .frame(width: 11, height: 11)
                    Circle()
                        .fill(Color(red: 1.0, green: 0.74, blue: 0.18))
                        .frame(width: 11, height: 11)
                    Circle()
                        .fill(Color(red: 0.15, green: 0.79, blue: 0.25))
                        .frame(width: 11, height: 11)
                }

                Spacer(minLength: 4)

                if let active = sessionManager.activeSession {
                    Text("iTerm — \(active.engine.promptDisplayPath)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(theme.foreground.swiftUIColor.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text(AppIdentity.displayName)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(theme.foreground.swiftUIColor)
                }

                Spacer(minLength: 4)

                HStack(spacing: 12) {
                    Button(action: onCopyAll) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 13))
                            .foregroundColor(theme.foreground.swiftUIColor.opacity(0.75))
                    }
                    Button(action: onClear) {
                        Image(systemName: "trash")
                            .font(.system(size: 13))
                            .foregroundColor(theme.foreground.swiftUIColor.opacity(0.75))
                    }
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            _ = sessionManager.createSession()
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.foreground.swiftUIColor)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(theme.headerBackground.swiftUIColor)

            // Multiple terminal tabs bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(sessionManager.sessions) { session in
                        let isActive = session.id == sessionManager.activeSession?.id
                        HStack(spacing: 6) {
                            Image(systemName: "terminal")
                                .font(.system(size: 10))
                            Text(session.title)
                                .font(.system(size: 11, weight: isActive ? .semibold : .regular, design: .monospaced))
                                .lineLimit(1)

                            if sessionManager.sessions.count > 1 {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        sessionManager.closeSession(id: session.id)
                                    }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(theme.foreground.swiftUIColor.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .foregroundColor(isActive ? theme.foreground.swiftUIColor : theme.foreground.swiftUIColor.opacity(0.55))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isActive ? theme.background.swiftUIColor : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                sessionManager.selectSession(id: session.id)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }
            .background(theme.headerBackground.swiftUIColor.opacity(0.85))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.white.opacity(theme.isDark ? 0.10 : 0.15))
                    .frame(height: 0.5)
            }
        }
    }
}
