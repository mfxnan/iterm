import SwiftUI
import FileSystem

struct FilePreviewView: View {
    let entry: FileEntry
    @ObservedObject var fileSystem: SandboxFileSystem
    let onEdit: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var textPreview: String?
    @State private var binarySize: Int?

    var body: some View {
        NavigationStack {
            Group {
                if let textPreview {
                    ScrollView {
                        Text(textPreview.isEmpty ? "(empty file)" : textPreview)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(textPreview.isEmpty ? .secondary : .primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .textSelection(.enabled)
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "doc.fill")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text(entry.name)
                            .font(.headline.monospaced())
                        Text("Binary file • \(binarySize ?? Int(entry.size)) bytes")
                            .font(.caption.monospaced())
                            .foregroundColor(.secondary)
                    }
                    .padding()
                }
            }
            .navigationTitle(entry.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
                if textPreview != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Edit", action: onEdit)
                            .bold()
                    }
                }
            }
            .onAppear(perform: loadPreview)
        }
    }

    private func loadPreview() {
        if let text = try? fileSystem.readText(at: entry.url) {
            textPreview = text
        } else if let data = try? fileSystem.readData(at: entry.url) {
            binarySize = data.count
        }
    }
}
