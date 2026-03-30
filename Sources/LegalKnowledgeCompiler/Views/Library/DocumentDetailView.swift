import SwiftUI
import LKCCore

struct DocumentDetailView: View {
    let documentId: String
    @Environment(LibraryViewModel.self) private var vm
    @State private var document: Document?
    @State private var relatedNodes: [GraphNode] = []

    var body: some View {
        HSplitView {
            // Main content
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let doc = document {
                        // Header
                        VStack(alignment: .leading, spacing: 8) {
                            Text(doc.title)
                                .font(.title.bold())

                            HStack {
                                if let docType = doc.documentType {
                                    Label(docType.rawValue.replacingOccurrences(of: "_", with: " ").capitalized,
                                          systemImage: "doc.text")
                                }
                                Label(doc.fileType.rawValue.uppercased(), systemImage: "doc")
                                if let pages = doc.pageCount {
                                    Label("\(pages) pages", systemImage: "book.pages")
                                }
                                if let words = doc.wordCount {
                                    Label("\(words) words", systemImage: "textformat.size")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        Divider()

                        // Raw text content
                        if let text = doc.rawText {
                            Text(text)
                                .font(.body)
                                .textSelection(.enabled)
                        } else {
                            ContentUnavailableView("No text content", systemImage: "doc.questionmark")
                        }
                    } else {
                        ProgressView("Loading document...")
                    }
                }
                .padding()
            }
            .frame(minWidth: 400)

            // Graph context sidebar
            VStack(alignment: .leading, spacing: 12) {
                Text("Related Concepts")
                    .font(.headline)
                    .padding(.horizontal)
                    .padding(.top)

                if relatedNodes.isEmpty {
                    ContentUnavailableView("No connections yet", systemImage: "point.3.connected.trianglepath.dotted",
                                          description: Text("Entities will appear here after ingestion."))
                } else {
                    List(relatedNodes, id: \.id) { node in
                        HStack {
                            Image(systemName: iconForNodeType(node.nodeType))
                                .foregroundStyle(.accent)
                            VStack(alignment: .leading) {
                                Text(node.name)
                                    .font(.subheadline)
                                Text(node.nodeType.rawValue.capitalized)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .frame(width: 250)
            .background(.background.secondary)
        }
        .task(id: documentId) {
            document = await vm.loadDocument(id: documentId)
            relatedNodes = await vm.loadRelatedNodes(documentId: documentId)
        }
    }

    private func iconForNodeType(_ type: NodeType) -> String {
        switch type {
        case .concept: return "lightbulb"
        case .rule: return "scalemass"
        case .case_: return "building.columns"
        case .course: return "book"
        case .note: return "note.text"
        case .statute: return "scroll"
        }
    }
}
