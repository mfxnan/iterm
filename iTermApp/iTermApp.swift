import SwiftUI
import AppCore
import SettingsManager
import SessionManager
import FileSystem
import PackageManager

@main
struct iTermApp: App {
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var sessionManager = SessionManager.shared
    @StateObject private var fileSystem = SandboxFileSystem.shared
    @StateObject private var packageManager = PackageManager.shared

    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showSplash {
                    SplashScreenView()
                        .transition(.opacity)
                } else {
                    MainTabView(
                        sessionManager: sessionManager,
                        settings: settings,
                        fileSystem: fileSystem,
                        packageManager: packageManager
                    )
                    .transition(.opacity)
                }
            }
            .preferredColorScheme(resolvedColorScheme)
            .task {
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                withAnimation(.easeOut(duration: 0.35)) {
                    showSplash = false
                }
            }
        }
    }

    private var resolvedColorScheme: ColorScheme? {
        switch settings.appearanceMode {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}
