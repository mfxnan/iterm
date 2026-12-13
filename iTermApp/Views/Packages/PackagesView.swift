import SwiftUI
import PackageManager
import SettingsManager

struct PackagesView: View {
    @ObservedObject var packageManager: PackageManager
    @ObservedObject var settings: SettingsManager

    @State private var searchQuery = ""
    @State private var statusBanner: String?

    var body: some View {
        NavigationStack {
            List {
                if let statusBanner {
                    Section {
                        Text(statusBanner)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(Color(red: 0.19, green: 0.82, blue: 0.35))
                    }
                }

                Section("Available Packages (\(filteredPackages.count))") {
                    ForEach(filteredPackages) { pkg in
                        packageRow(pkg)
                    }
                }
            }
            .searchable(text: $searchQuery, prompt: "Search pkg catalog (python, node, git...)")
            .navigationTitle("Packages")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            _ = packageManager.updateIndex()
                            statusBanner = "pkg update: \(packageManager.catalog.count) packages indexed."
                        } label: {
                            Label("pkg update", systemImage: "arrow.clockwise")
                        }

                        Button {
                            let upgraded = packageManager.upgradeAll()
                            statusBanner = upgraded.isEmpty
                                ? "All installed packages are up to date."
                                : "Upgraded: \(upgraded.joined(separator: ", "))"
                        } label: {
                            Label("pkg upgrade", systemImage: "arrow.up.circle")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }

    private var filteredPackages: [PackageDescriptor] {
        packageManager.search(searchQuery)
    }

    private func packageRow(_ pkg: PackageDescriptor) -> some View {
        let isInstalled = packageManager.isInstalled(pkg.id)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(pkg.name)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                        Text(pkg.version)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    Text(pkg.description)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    toggleInstall(pkg, isInstalled: isInstalled)
                } label: {
                    Text(isInstalled ? "Uninstall" : "Install")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(isInstalled ? Color.red.opacity(0.18) : Color(red: 0.19, green: 0.82, blue: 0.35))
                        )
                        .foregroundColor(isInstalled ? .red : .black)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Label(pkg.category.rawValue, systemImage: "tag")
                Text("•")
                Text("bin: \(pkg.binaries.joined(separator: ", "))")
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundColor(.secondary)

            Text(pkg.iosImplementationNote)
                .font(.caption2)
                .foregroundColor(.secondary.opacity(0.85))
        }
        .padding(.vertical, 4)
    }

    private func toggleInstall(_ pkg: PackageDescriptor, isInstalled: Bool) {
        do {
            if isInstalled {
                _ = try packageManager.uninstall(pkg.id)
                statusBanner = "Uninstalled \(pkg.id)"
            } else {
                let installed = try packageManager.install(pkg.id)
                statusBanner = "Installed: \(installed.map(\.id).joined(separator: ", "))"
            }
        } catch {
            statusBanner = error.localizedDescription
        }
    }
}
