import SwiftUI
import AppCore
import SessionManager
import SettingsManager
import FileSystem
import PackageManager
import TerminalUI

struct MainTabView: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject var settings: SettingsManager
    @ObservedObject var fileSystem: SandboxFileSystem
    @ObservedObject var packageManager: PackageManager

    @State private var selectedTab: AppTab = .terminal

    var body: some View {
        TabView(selection: $selectedTab) {
            TerminalView(sessionManager: sessionManager, settings: settings)
                .tabItem {
                    Label(AppTab.terminal.rawValue, systemImage: AppTab.terminal.systemImage)
                }
                .tag(AppTab.terminal)

            FileManagerView(fileSystem: fileSystem, settings: settings)
                .tabItem {
                    Label(AppTab.files.rawValue, systemImage: AppTab.files.systemImage)
                }
                .tag(AppTab.files)

            PackagesView(packageManager: packageManager, settings: settings)
                .tabItem {
                    Label(AppTab.packages.rawValue, systemImage: AppTab.packages.systemImage)
                }
                .tag(AppTab.packages)

            SettingsView(settings: settings, sessionManager: sessionManager)
                .tabItem {
                    Label(AppTab.settings.rawValue, systemImage: AppTab.settings.systemImage)
                }
                .tag(AppTab.settings)
        }
        .tint(Color(red: 0.19, green: 0.82, blue: 0.35))
        .sheet(item: editorBinding) { item in
            FileEditorView(fileURL: item.url, fileSystem: fileSystem)
        }
    }

    private var editorBinding: Binding<EditableFileItem?> {
        Binding(
            get: {
                sessionManager.editorFileURL.map { EditableFileItem(url: $0) }
            },
            set: { newValue in
                sessionManager.editorFileURL = newValue?.url
            }
        )
    }
}

private struct EditableFileItem: Identifiable {
    let url: URL
    var id: String { url.path }
}
