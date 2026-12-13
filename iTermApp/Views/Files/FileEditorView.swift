import SwiftUI
import FileSystem

struct FileEditorView: View {
    let fileURL: URL
    @ObservedObject var fileSystem: SandboxFileSystem
    @Environment(\.dismiss) private var dismiss

    @State private var content: String = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            TextEditor(text: $content)
                .font(.system(size: 13, design: .monospaced))
                .padding(8)
                .navigationTitle(fileURL.lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Save") { save() }
                            .bold()
                    }
                }
                .onAppear(perform: load)
                .alert("Error", isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(errorMessage ?? "")
                }
        }
    }

    private func load() {
        do {
            content = try fileSystem.readText(at: fileURL)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        do {
            try fileSystem.writeText(content, to: fileURL)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
