import SwiftUI
import UniformTypeIdentifiers
import AppCore
import FileSystem
import SettingsManager

struct FileManagerView: View {
    @ObservedObject var fileSystem: SandboxFileSystem
    @ObservedObject var settings: SettingsManager

    @State private var currentDirectory: URL
    @State private var entries: [FileEntry] = []
    @State private var showHidden = false
    @State private var searchQuery = ""

    @State private var showCreateFolderAlert = false
    @State private var showCreateFileAlert = false
    @State private var newItemName = ""

    @State private var selectedEntryForEdit: FileEntry?
    @State private var selectedEntryForPreview: FileEntry?
    @State private var entryToRenameOrMove: FileEntry?
    @State private var moveTargetName = ""
    @State private var clipboardCopyEntry: FileEntry?

    @State private var showFileImporter = false
    @State private var exportDocument: ExportedSandboxFile?
    @State private var showFileExporter = false
    @State private var errorMessage: String?

    init(fileSystem: SandboxFileSystem, settings: SettingsManager) {
        self.fileSystem = fileSystem
        self.settings = settings
        _currentDirectory = State(initialValue: fileSystem.homeURL)
    }

    var body: some View {
        NavigationStack {
            List {
                if !filteredEntries.isEmpty {
                    ForEach(filteredEntries) { entry in
                        row(for: entry)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    deleteEntry(entry)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }

                                Button {
                                    entryToRenameOrMove = entry
                                    moveTargetName = entry.name
                                } label: {
                                    Label("Move", systemImage: "folder")
                                }
                                .tint(.orange)
                            }
                            .contextMenu {
                                if !entry.isDirectory {
                                    Button { selectedEntryForPreview = entry } label: {
                                        Label("Preview", systemImage: "eye")
                                    }
                                    Button { selectedEntryForEdit = entry } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }
                                    Button { exportEntry(entry) } label: {
                                        Label("Export to iOS Files", systemImage: "square.and.arrow.up")
                                    }
                                }
                                Button { clipboardCopyEntry = entry } label: {
                                    Label("Copy", systemImage: "doc.on.doc")
                                }
                                Button {
                                    entryToRenameOrMove = entry
                                    moveTargetName = entry.name
                                } label: {
                                    Label("Move / Rename", systemImage: "arrow.right.doc.on.clipboard")
                                }
                                Button(role: .destructive) { deleteEntry(entry) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                } else {
                    Text("Empty directory")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
            .searchable(text: $searchQuery, prompt: "Filter files")
            .navigationTitle(fileSystem.displayPath(for: currentDirectory))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 12) {
                        if currentDirectory != fileSystem.rootURL {
                            Button {
                                currentDirectory = currentDirectory.deletingLastPathComponent()
                                reload()
                            } label: {
                                Image(systemName: "chevron.left")
                            }
                        }
                        Button {
                            currentDirectory = fileSystem.homeURL
                            reload()
                        } label: {
                            Image(systemName: "house")
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            newItemName = ""
                            showCreateFileAlert = true
                        } label: {
                            Label("New File", systemImage: "doc.badge.plus")
                        }

                        Button {
                            newItemName = ""
                            showCreateFolderAlert = true
                        } label: {
                            Label("New Folder", systemImage: "folder.badge.plus")
                        }

                        if let copyItem = clipboardCopyEntry {
                            Button {
                                pasteCopiedItem(copyItem)
                            } label: {
                                Label("Paste '\(copyItem.name)' Here", systemImage: "doc.on.clipboard")
                            }
                        }

                        Divider()

                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Import from iOS Files", systemImage: "square.and.arrow.down")
                        }

                        Toggle(isOn: $showHidden) {
                            Label("Show Hidden Files", systemImage: "eye")
                        }
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                }
            }
            .onAppear(perform: reload)
            .onChange(of: showHidden) { _ in reload() }
            .onReceive(fileSystem.didChange) { _ in reload() }
            .sheet(item: $selectedEntryForEdit) { entry in
                FileEditorView(fileURL: entry.url, fileSystem: fileSystem)
            }
            .sheet(item: $selectedEntryForPreview) { entry in
                FilePreviewView(entry: entry, fileSystem: fileSystem) {
                    selectedEntryForPreview = nil
                    selectedEntryForEdit = entry
                }
            }
            .alert("New Folder", isPresented: $showCreateFolderAlert) {
                TextField("Folder name", text: $newItemName)
                Button("Create") { createFolder() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("New File", isPresented: $showCreateFileAlert) {
                TextField("File name", text: $newItemName)
                Button("Create") { createFile() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Move / Rename", isPresented: Binding(
                get: { entryToRenameOrMove != nil },
                set: { if !$0 { entryToRenameOrMove = nil } }
            )) {
                TextField("New name or relative path", text: $moveTargetName)
                Button("Move") { performMove() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("File Error", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.item],
                allowsMultipleSelection: true
            ) { result in
                handleImport(result)
            }
            .fileExporter(
                isPresented: $showFileExporter,
                document: exportDocument,
                contentType: .data,
                defaultFilename: exportDocument?.filename ?? "export"
            ) { _ in }
        }
    }

    private var filteredEntries: [FileEntry] {
        guard !searchQuery.isEmpty else { return entries }
        return entries.filter { $0.name.localizedCaseInsensitiveContains(searchQuery) }
    }

    private func row(for entry: FileEntry) -> some View {
        Button {
            if entry.isDirectory {
                currentDirectory = entry.url
                reload()
            } else {
                selectedEntryForPreview = entry
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: entry.isDirectory ? "folder.fill" : "doc.text.fill")
                    .foregroundColor(entry.isDirectory ? .blue : Color(red: 0.19, green: 0.82, blue: 0.35))
                    .font(.system(size: 20))
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundColor(.primary)
                    Text("\(entry.permissionString)  •  \(entry.isDirectory ? "Folder" : entry.formattedSize)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                Spacer()
                if entry.isDirectory {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func reload() {
        do {
            entries = try fileSystem.listDirectory(at: currentDirectory, includeHidden: showHidden)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createFolder() {
        let name = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let url = fileSystem.resolveURL(name, currentDirectory: currentDirectory)
        do {
            try fileSystem.createDirectory(at: url, intermediates: false)
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createFile() {
        let name = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let url = fileSystem.resolveURL(name, currentDirectory: currentDirectory)
        do {
            try fileSystem.createFile(at: url, content: "")
            reload()
            selectedEntryForEdit = try? fileSystem.entry(at: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteEntry(_ entry: FileEntry) {
        do {
            try fileSystem.deleteItem(at: entry.url, recursive: true)
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func pasteCopiedItem(_ entry: FileEntry) {
        let dst = currentDirectory.appendingPathComponent(entry.name)
        do {
            try fileSystem.copyItem(from: entry.url, to: dst, recursive: true)
            clipboardCopyEntry = nil
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func performMove() {
        guard let entry = entryToRenameOrMove else { return }
        let targetName = moveTargetName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetName.isEmpty else { return }
        let dst = fileSystem.resolveURL(targetName, currentDirectory: currentDirectory)
        do {
            try fileSystem.moveItem(from: entry.url, to: dst)
            entryToRenameOrMove = nil
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let dst = currentDirectory.appendingPathComponent(url.lastPathComponent)
                try fileSystem.writeData(data, to: dst)
            }
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func exportEntry(_ entry: FileEntry) {
        do {
            let data = try fileSystem.readData(at: entry.url)
            exportDocument = ExportedSandboxFile(data: data, filename: entry.name)
            showFileExporter = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ExportedSandboxFile: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data
    var filename: String

    init(data: Data, filename: String) {
        self.data = data
        self.filename = filename
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
        self.filename = "file"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
