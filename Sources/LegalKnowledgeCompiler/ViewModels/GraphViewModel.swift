import Foundation
import SwiftUI
import LKCCore
import LKCGraph

@Observable
public final class GraphViewModel {
    private let graphEngine: GraphEngine

    public var nodes: [GraphNode] = []
    public var edges: [GraphEdge] = []
    public var nodePositions: [String: CGPoint] = [:]
    public var isLoading: Bool = false

    public init(graphEngine: GraphEngine) {
        self.graphEngine = graphEngine
    }

    @MainActor
    public func loadGraph(courseId: String?) async {
        isLoading = true
        defer { isLoading = false }

        do {
            let subgraph: GraphSubset
            if let courseId = courseId {
                subgraph = try await graphEngine.courseSubgraph(courseId: courseId)
            } else {
                // Load all nodes (limited for performance)
                let filter = NodeFilter(courseIds: nil, nodeTypes: nil, dateRange: nil, minConfidence: nil, searchText: nil)
                let allNodes = try await graphEngine.findNodes(filter: filter)
                subgraph = GraphSubset(nodes: allNodes, edges: [])
            }

            nodes = subgraph.nodes
            edges = subgraph.edges
            layoutNodes()
        } catch {
            print("[GraphViewModel] Failed to load graph: \(error)")
        }
    }

    @MainActor
    public func loadNode(id: String) async -> GraphNode? {
        do {
            return try await graphEngine.getNode(id: id)
        } catch {
            print("[GraphViewModel] Failed to load node \(id): \(error)")
            return nil
        }
    }

    @MainActor
    public func loadNeighbors(nodeId: String) async -> GraphSubset {
        do {
            return try await graphEngine.neighbors(of: nodeId, depth: 1)
        } catch {
            print("[GraphViewModel] Failed to load neighbors: \(error)")
            return GraphSubset(nodes: [], edges: [])
        }
    }

    /// Simple force-directed layout (placeholder for a real physics simulation)
    private func layoutNodes() {
        guard !nodes.isEmpty else { return }

        let centerX: CGFloat = 400
        let centerY: CGFloat = 300
        let radius: CGFloat = min(centerX, centerY) * 0.8

        // Initial circular layout
        for (index, node) in nodes.enumerated() {
            let angle = (2.0 * .pi * CGFloat(index)) / CGFloat(nodes.count)
            let x = centerX + radius * cos(angle)
            let y = centerY + radius * sin(angle)
            nodePositions[node.id] = CGPoint(x: x, y: y)
        }

        // Simple force-directed iterations
        let iterations = 50
        let repulsion: CGFloat = 5000
        let attraction: CGFloat = 0.01

        for _ in 0..<iterations {
            var forces: [String: CGPoint] = [:]
            for node in nodes { forces[node.id] = .zero }

            // Repulsion between all pairs
            for i in 0..<nodes.count {
                for j in (i+1)..<nodes.count {
                    guard let posI = nodePositions[nodes[i].id],
                          let posJ = nodePositions[nodes[j].id] else { continue }

                    let dx = posI.x - posJ.x
                    let dy = posI.y - posJ.y
                    let dist = max(hypot(dx, dy), 1)
                    let force = repulsion / (dist * dist)

                    let fx = (dx / dist) * force
                    let fy = (dy / dist) * force

                    forces[nodes[i].id]!.x += fx
                    forces[nodes[i].id]!.y += fy
                    forces[nodes[j].id]!.x -= fx
                    forces[nodes[j].id]!.y -= fy
                }
            }

            // Attraction along edges
            for edge in edges {
                guard let posS = nodePositions[edge.sourceNodeId],
                      let posT = nodePositions[edge.targetNodeId] else { continue }

                let dx = posT.x - posS.x
                let dy = posT.y - posS.y

                forces[edge.sourceNodeId]!.x += dx * attraction
                forces[edge.sourceNodeId]!.y += dy * attraction
                forces[edge.targetNodeId]!.x -= dx * attraction
                forces[edge.targetNodeId]!.y -= dy * attraction
            }

            // Apply forces
            for node in nodes {
                guard var pos = nodePositions[node.id],
                      let force = forces[node.id] else { continue }
                pos.x += force.x * 0.1
                pos.y += force.y * 0.1
                // Clamp to bounds
                pos.x = max(50, min(750, pos.x))
                pos.y = max(50, min(550, pos.y))
                nodePositions[node.id] = pos
            }
        }
    }
}
