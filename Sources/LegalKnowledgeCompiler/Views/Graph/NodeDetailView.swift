import SwiftUI
import LKCCore

struct NodeDetailView: View {
    let nodeId: String
    @Environment(GraphViewModel.self) private var vm
    @State private var node: GraphNode?
    @State private var neighbors: [GraphNode] = []
    @State private var edges: [GraphEdge] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let node = node {
                    // Header
                    HStack {
                        Image(systemName: iconForNodeType(node.nodeType))
                            .font(.title)
                            .foregroundStyle(.accent)

                        VStack(alignment: .leading) {
                            Text(node.name)
                                .font(.title2.bold())
                            HStack {
                                Text(node.nodeType.rawValue.capitalized)
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(.fill.tertiary)
                                    .clipShape(Capsule())

                                Text("Confidence: \(String(format: "%.0f%%", node.confidence * 100))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    if let description = node.description {
                        Text(description)
                            .font(.body)
                    }

                    Divider()

                    // Connections
                    Text("Connections (\(edges.count))")
                        .font(.headline)

                    ForEach(edges, id: \.id) { edge in
                        HStack {
                            Text(edge.edgeType.rawValue.replacingOccurrences(of: "_", with: " "))
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.blue.opacity(0.1))
                                .clipShape(Capsule())

                            if let neighbor = neighbors.first(where: { $0.id == edge.targetNodeId || $0.id == edge.sourceNodeId }) {
                                if neighbor.id != node.id {
                                    Text(neighbor.name)
                                        .font(.subheadline)
                                }
                            }

                            Spacer()

                            Text(String(format: "%.0f%%", edge.confidence * 100))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }

                    // Metadata
                    if let metadata = node.metadata, !metadata.isEmpty {
                        Divider()
                        Text("Metadata")
                            .font(.headline)

                        ForEach(Array(metadata.keys.sorted()), id: \.self) { key in
                            HStack {
                                Text(key)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(metadata[key] ?? "")
                                    .font(.caption)
                            }
                        }
                    }
                } else {
                    ProgressView("Loading node...")
                }
            }
            .padding()
        }
        .task(id: nodeId) {
            node = await vm.loadNode(id: nodeId)
            let result = await vm.loadNeighbors(nodeId: nodeId)
            neighbors = result.nodes
            edges = result.edges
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
