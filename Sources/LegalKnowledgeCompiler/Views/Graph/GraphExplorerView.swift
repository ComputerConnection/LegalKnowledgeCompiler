import SwiftUI
import LKCCore

struct GraphExplorerView: View {
    @Environment(GraphViewModel.self) private var vm
    @Binding var selectedNodeId: String?
    @State private var filterCourseId: String?
    @State private var filterNodeType: NodeType?
    @State private var searchText: String = ""

    var body: some View {
        VStack(spacing: 0) {
            // Filter bar
            HStack {
                TextField("Search nodes...", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 300)

                Picker("Type", selection: $filterNodeType) {
                    Text("All Types").tag(nil as NodeType?)
                    ForEach(NodeType.allCases, id: \.self) { type in
                        Text(type.rawValue.capitalized).tag(type as NodeType?)
                    }
                }
                .frame(width: 150)

                Spacer()

                Text("\(vm.nodes.count) nodes, \(vm.edges.count) edges")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            Divider()

            // Graph visualization area
            GeometryReader { geometry in
                ZStack {
                    // Background
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { selectedNodeId = nil }

                    // Canvas-based graph rendering
                    Canvas { context, size in
                        // Draw edges
                        for edge in vm.edges {
                            guard let sourcePos = vm.nodePositions[edge.sourceNodeId],
                                  let targetPos = vm.nodePositions[edge.targetNodeId] else { continue }

                            var path = Path()
                            path.move(to: sourcePos)
                            path.addLine(to: targetPos)

                            let opacity = edge.confidence * 0.5
                            context.stroke(path, with: .color(.secondary.opacity(opacity)), lineWidth: 1)
                        }

                        // Draw nodes
                        for node in vm.nodes {
                            guard let position = vm.nodePositions[node.id] else { continue }

                            let isSelected = node.id == selectedNodeId
                            let radius: CGFloat = isSelected ? 12 : 8
                            let color = colorForNodeType(node.nodeType)

                            let rect = CGRect(
                                x: position.x - radius,
                                y: position.y - radius,
                                width: radius * 2,
                                height: radius * 2
                            )

                            context.fill(Path(ellipseIn: rect), with: .color(color))

                            if isSelected {
                                context.stroke(Path(ellipseIn: rect.insetBy(dx: -2, dy: -2)),
                                             with: .color(.primary), lineWidth: 2)
                            }

                            // Label
                            let text = Text(node.name).font(.caption2)
                            context.draw(text, at: CGPoint(x: position.x, y: position.y + radius + 10))
                        }
                    }
                    .onTapGesture { location in
                        // Hit test nodes
                        for node in vm.nodes {
                            guard let pos = vm.nodePositions[node.id] else { continue }
                            let distance = hypot(location.x - pos.x, location.y - pos.y)
                            if distance < 15 {
                                selectedNodeId = node.id
                                return
                            }
                        }
                        selectedNodeId = nil
                    }
                }
            }
        }
        .navigationTitle("Knowledge Graph")
        .task {
            await vm.loadGraph(courseId: filterCourseId)
        }
        .onChange(of: filterCourseId) { _, newValue in
            Task { await vm.loadGraph(courseId: newValue) }
        }
    }

    private func colorForNodeType(_ type: NodeType) -> Color {
        switch type {
        case .concept: return .blue
        case .rule: return .orange
        case .case_: return .green
        case .course: return .purple
        case .note: return .yellow
        case .statute: return .red
        }
    }
}
