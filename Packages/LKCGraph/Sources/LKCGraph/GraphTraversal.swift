import Foundation
import LKCCore
import LKCDB
import GRDB

// MARK: - GraphTraversal

/// Provides graph traversal algorithms over the knowledge graph stored in SQLite.
///
/// All methods accept a GRDB `Database` connection so they can be called inside
/// ``DatabaseActor/read(_:)`` closures. The traversal operates on the `graph_nodes`
/// and `graph_edges` tables.
public struct GraphTraversal: Sendable {

    public init() {}

    /// Returns the neighborhood of a node up to a given depth via breadth-first traversal.
    ///
    /// Starting from the node with ID `nodeId`, this method expands outward through
    /// both outgoing and incoming edges, collecting all reachable nodes up to `depth`
    /// hops away.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - nodeId: The starting node ID.
    ///   - depth: The maximum number of hops from the starting node (must be >= 1).
    /// - Returns: A ``GraphSubset`` containing all discovered nodes and edges.
    /// - Throws: ``LKCError/nodeNotFound(id:)`` if the starting node does not exist.
    public func neighbors(in db: Database, nodeId: String, depth: Int) throws -> GraphSubset {
        let nodeRepo = NodeRepository()
        let edgeRepo = EdgeRepository()

        guard let startNode = try nodeRepo.get(in: db, id: nodeId) else {
            throw LKCError.nodeNotFound(id: nodeId)
        }

        var visitedNodeIds: Set<String> = [nodeId]
        var allNodes: [GraphNode] = [startNode]
        var allEdges: [GraphEdge] = []
        var frontier: Set<String> = [nodeId]

        for _ in 0..<depth {
            var nextFrontier: Set<String> = []

            for currentId in frontier {
                // Outgoing edges
                let outgoing = try edgeRepo.findFromNode(in: db, nodeId: currentId)
                for edge in outgoing {
                    allEdges.append(edge)
                    if !visitedNodeIds.contains(edge.targetNodeId) {
                        visitedNodeIds.insert(edge.targetNodeId)
                        if let node = try nodeRepo.get(in: db, id: edge.targetNodeId) {
                            allNodes.append(node)
                        }
                        nextFrontier.insert(edge.targetNodeId)
                    }
                }

                // Incoming edges
                let incoming = try edgeRepo.findToNode(in: db, nodeId: currentId)
                for edge in incoming {
                    allEdges.append(edge)
                    if !visitedNodeIds.contains(edge.sourceNodeId) {
                        visitedNodeIds.insert(edge.sourceNodeId)
                        if let node = try nodeRepo.get(in: db, id: edge.sourceNodeId) {
                            allNodes.append(node)
                        }
                        nextFrontier.insert(edge.sourceNodeId)
                    }
                }
            }

            frontier = nextFrontier
            if frontier.isEmpty { break }
        }

        // Deduplicate edges by ID
        var seenEdgeIds: Set<String> = []
        let uniqueEdges = allEdges.filter { edge in
            if seenEdgeIds.contains(edge.id) { return false }
            seenEdgeIds.insert(edge.id)
            return true
        }

        return GraphSubset(nodes: allNodes, edges: uniqueEdges)
    }

    /// Finds the shortest path between two nodes using breadth-first search.
    ///
    /// The search traverses both outgoing and incoming edges (undirected BFS).
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - from: The starting node ID.
    ///   - to: The destination node ID.
    /// - Returns: An ordered array of ``GraphNode`` values forming the shortest path
    ///   (including both endpoints), or `nil` if no path exists.
    /// - Throws: ``LKCError/nodeNotFound(id:)`` if either endpoint does not exist.
    public func shortestPath(in db: Database, from: String, to: String) throws -> [GraphNode]? {
        let nodeRepo = NodeRepository()
        let edgeRepo = EdgeRepository()

        guard try nodeRepo.get(in: db, id: from) != nil else {
            throw LKCError.nodeNotFound(id: from)
        }
        guard try nodeRepo.get(in: db, id: to) != nil else {
            throw LKCError.nodeNotFound(id: to)
        }

        if from == to {
            if let node = try nodeRepo.get(in: db, id: from) {
                return [node]
            }
            return nil
        }

        // BFS with parent tracking
        var visited: Set<String> = [from]
        var queue: [String] = [from]
        var parentMap: [String: String] = [:]

        bfs: while !queue.isEmpty {
            let currentId = queue.removeFirst()

            // Get all neighbors (both directions)
            let outgoing = try edgeRepo.findFromNode(in: db, nodeId: currentId)
            let incoming = try edgeRepo.findToNode(in: db, nodeId: currentId)

            var neighborIds: [String] = []
            for edge in outgoing {
                neighborIds.append(edge.targetNodeId)
            }
            for edge in incoming {
                neighborIds.append(edge.sourceNodeId)
            }

            for neighborId in neighborIds {
                if visited.contains(neighborId) { continue }
                visited.insert(neighborId)
                parentMap[neighborId] = currentId
                if neighborId == to { break bfs }
                queue.append(neighborId)
            }
        }

        // Reconstruct path
        guard parentMap[to] != nil else { return nil }

        var path: [String] = [to]
        var current = to
        while let parent = parentMap[current] {
            path.append(parent)
            current = parent
        }
        path.reverse()

        // Resolve node IDs to GraphNode objects
        let nodes: [GraphNode] = try path.compactMap { nodeId in
            try nodeRepo.get(in: db, id: nodeId)
        }

        guard nodes.count == path.count else { return nil }
        return nodes
    }

    /// Returns the full subgraph for a given course.
    ///
    /// Fetches all nodes belonging to the course and all edges where both endpoints
    /// are within the course subgraph.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - courseId: The course ID to extract the subgraph for.
    /// - Returns: A ``GraphSubset`` containing all nodes and intra-course edges.
    public func subgraph(in db: Database, courseId: String) throws -> GraphSubset {
        let nodeRepo = NodeRepository()

        // Get all nodes for this course
        let nodes = try nodeRepo.findByCourse(in: db, courseId: courseId)
        let nodeIdSet = Set(nodes.map(\.id))

        // Get all edges where both source and target are in the course
        var courseEdges: [GraphEdge] = []
        let edgeRepo = EdgeRepository()

        for node in nodes {
            let outgoing = try edgeRepo.findFromNode(in: db, nodeId: node.id)
            for edge in outgoing {
                if nodeIdSet.contains(edge.targetNodeId) {
                    courseEdges.append(edge)
                }
            }
        }

        // Deduplicate edges
        var seenEdgeIds: Set<String> = []
        let uniqueEdges = courseEdges.filter { edge in
            if seenEdgeIds.contains(edge.id) { return false }
            seenEdgeIds.insert(edge.id)
            return true
        }

        return GraphSubset(nodes: nodes, edges: uniqueEdges)
    }
}
