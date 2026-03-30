import SwiftUI
import UniformTypeIdentifiers

struct DropZoneView: View {
    let onDrop: ([URL]) -> Void
    @State private var isTargeted: Bool = false

    private let supportedTypes: [UTType] = [
        .pdf, .plainText, .rtf,
        UTType(filenameExtension: "docx") ?? .data,
        UTType(filenameExtension: "md") ?? .plainText,
    ]

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 48))
                .foregroundStyle(isTargeted ? .accent : .secondary)

            Text("Drop files here")
                .font(.title3)
                .foregroundStyle(isTargeted ? .primary : .secondary)

            Text("PDF, DOCX, Markdown, TXT, RTF")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Button("Browse Files") {
                let panel = NSOpenPanel()
                panel.allowsMultipleSelection = true
                panel.canChooseDirectories = true
                panel.allowedContentTypes = supportedTypes
                if panel.runModal() == .OK {
                    onDrop(panel.urls)
                }
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8]))
                .foregroundStyle(isTargeted ? .accent : .secondary.opacity(0.3))
        )
        .background(isTargeted ? Color.accentColor.opacity(0.05) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            Task {
                var urls: [URL] = []
                for provider in providers {
                    if let data = try? await provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? Data,
                       let url = URL(dataRepresentation: data, relativeTo: nil) {
                        urls.append(url)
                    }
                }
                if !urls.isEmpty {
                    onDrop(urls)
                }
            }
            return true
        }
    }
}
