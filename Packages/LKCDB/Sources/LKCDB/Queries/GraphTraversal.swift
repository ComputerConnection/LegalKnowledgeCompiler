import Foundation
import GRDB
import LKCCore

/// Provides graph traversal queries using recursive Common Table Expressions (CTEs).
///
/// These methods operate on the `graph_nodes` and `graph_edges` tables to answer
/// connectivity questions about the knowledge graph.
public struct GraphTraversal: Sendable {

    public init() {}

    // MARK: - Date Formatting

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func stringToDate(_ string: String) -> Date {
        iso8601Formatter.date(from: string) ?? Date()
    }

    // MARK: - Row Mapping

    private static func nodeFromRow(_ row: Row) -> GraphNode {
        let metadataString: String? = row["metadata"]
        var metadata: [String: String]?
        if let metadataString,
           let data = metadataString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            metadata = decoded
        }

        return GraphNode(
            id: row["id"],
            nodeType: NodeType(rawValue: row["node_type"]) ?? .concept,
            name: row["name"],
            description: row["description"],
            canonicalName: row["canonical_name"],
            sourceDocId: row["source_doc_id"],
            courseId: row["course_id"],
            confidence: row["confidence"] ?? 1.0,
            metadata: metadata,
            createdAt: stringToDate(row["created_at"]),
            updatedAt: stringToDate(row["updated_at"])
        )
    }

    private static func edgeFromRow(_ row: Row) -> GraphEdge {
        let metadataString: String? = row["metadata"]
        var metadata: [String: String]?
        if let metadataString,
           let data = metadataString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            metadata = decoded
        }

        return GraphEdge(
            id: row["id"],
            sourceNodeId: row["source_node_id"],
            targetNodeId: row["target_node_id"],
            edgeType: EdgeType(rawValue: row["edge_type"]) ?? .relatesTo,
            relationSubtype: row["relation_subtype"],
            weight: row["weight"] ?? 1.0,
            confidence: row["confidence"] ?? 1.0,
            sourceDocId: row["source_doc_id"],
            metadata: metadata,
            createdAt: stringToDate(row["created_at"]),
            updatedAt: stringToDate(row["updated_at"])
        )
    }

    // MARK: - Neighbor Traversal

    /// Finds all nodes reachable from a starting node within a given traversal depth,
    /// along with the edges connecting them.
    ///
    /// Uses a recursive CTE to walk outward from the starting node along edges
    /// (following both `source_node_id` and `target_node_id` directions).
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - nodeId: The starting node ID.
    ///   - depth: Maximum traversal depth (number of hops). Defaults to 1.
    /// - Returns: An array of `(GraphNode, GraphEdge)` pairs representing the neighbor
    ///   node and the edge that connects it to the traversal path.
    public func neighbors(
        in db: Database,
        nodeId: String,
        depth: Int = 1
    ) throws -> [(GraphNode, GraphEdge)] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                WITH RECURSIVE reachable(node_id, edge_id, lvl) AS (
                    -- Base case: direct neighbors via outgoing edges
                    SELECT e.target_node_id, e.id, 1
                    FROM graph_edges e
                    WHERE e.source_node_id = ?

                    UNION

                    -- Base case: direct neighbors via incoming edges
                    SELECT e.source_node_id, e.id, 1
                    FROM graph_edges e
                    WHERE e.target_node_id = ?

                    UNION

                    -- Recursive step: outgoing from already-reached nodes
                    SELECT e.target_node_id, e.id, r.lvl + 1
                    FROM reachable r
                    JOIN graph_edges e ON e.source_node_id = r.node_id
                    WHERE r.lvl < ?

                    UNION

                    -- Recursive step: incoming to already-reached nodes
                    SELECT e.source_node_id, e.id, r.lvl + 1
                    FROM reachable r
                    JOIN graph_edges e ON e.target_node_id = r.node_id
                    WHERE r.lvl < ?
                )
                SELECT DISTINCT
                    n.id, n.node_type, n.name, n.description, n.canonical_name,
                    n.source_doc_id, n.course_id, n.confidence, n.metadata,
                    n.created_at, n.updated_at,
                    e.id AS edge_id,
                    e.source_node_id, e.target_node_id, e.edge_type,
                    e.relation_subtype, e.weight, e.confidence AS edge_confidence,
                    e.source_doc_id AS edge_source_doc_id, e.metadata AS edge_metadata,
                    e.created_at AS edge_created_at, e.updated_at AS edge_updated_at
                FROM reachable r
                JOIN graph_nodes n ON n.id = r.node_id
                JOIN graph_edges e ON e.id = r.edge_id
                WHERE r.node_id != ?
                """,
            arguments: [nodeId, nodeId, depth, depth, nodeId]
        )

        return rows.map { row in
            let node = Self.nodeFromRow(row)

            // Build the edge from aliased columns
            let edgeMetadataString: String? = row["edge_metadata"]
            var edgeMetadata: [String: String]?
            if let edgeMetadataString,
               let data = edgeMetadataString.data(using: .utf8),
               let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
                edgeMetadata = decoded
            }

            let edge = GraphEdge(
                id: row["edge_id"],
                sourceNodeId: row["source_node_id"],
                targetNodeId: row["target_node_id"],
                edgeType: EdgeType(rawValue: row["edge_type"]) ?? .relatesTo,
                relationSubtype: row["relation_subtype"],
                weight: row["weight"] ?? 1.0,
                confidence: row["edge_confidence"] ?? 1.0,
                sourceDocId: row["edge_source_doc_id"],
                metadata: edgeMetadata,
                createdAt: Self.stringToDate(row["edge_created_at"]),
                updatedAt: Self.stringToDate(row["edge_updated_at"])
            )

            return (node, edge)
        }
    }

    // MARK: - Shortest Path

    /// Finds the shortest path between two nodes using a breadth-first recursive CTE.
    ///
    /// The path follows edges in either direction (undirected traversal). Returns `nil`
    /// if no path exists between the two nodes.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - fromId: The starting node ID.
    ///   - toId: The destination node ID.
    /// - Returns: An ordered array of `GraphNode` values representing the shortest path
    ///   (including both endpoints), or `nil` if no path exists.
    public func shortestPath(
        in db: Database,
        from fromId: String,
        to toId: String
    ) throws -> [GraphNode]? {
        // Use a recursive CTE that tracks the full path as a comma-separated string
        let rows = try Row.fetchAll(
            db,
            sql: """
                WITH RECURSIVE path_search(current_node, path, depth) AS (
                    -- Base case: start at the source node
                    SELECT ?, ?, 0

                    UNION

                    -- Recursive: follow outgoing edges
                    SELECT e.target_node_id,
                           p.path || ',' || e.target_node_id,
                           p.depth + 1
                    FROM path_search p
                    JOIN graph_edges e ON e.source_node_id = p.current_node
                    WHERE p.depth < 20
                      AND INSTR(p.path, e.target_node_id) = 0

                    UNION

                    -- Recursive: follow incoming edges
                    SELECT e.source_node_id,
                           p.path || ',' || e.source_node_id,
                           p.depth + 1
                    FROM path_search p
                    JOIN graph_edges e ON e.target_node_id = p.current_node
                    WHERE p.depth < 20
                      AND INSTR(p.path, e.source_node_id) = 0
                )
                SELECT path FROM path_search
                WHERE current_node = ?
                ORDER BY depth ASC
                LIMIT 1
                """,
            arguments: [fromId, fromId, toId]
        )

        guard let row = rows.first else { return nil }
        let pathString: String = row["path"]
        let nodeIds = pathString.components(separatedBy: ",")

        // Fetch all nodes in the path and order them
        guard !nodeIds.isEmpty else { return nil }

        let placeholders = nodeIds.map { _ in "?" }.joined(separator: ",")
        let nodeRows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_nodes WHERE id IN (\(placeholders))",
            arguments: StatementArguments(nodeIds)
        )

        let nodeMap = Dictionary(
            nodeRows.map { (Self.nodeFromRow($0).id, Self.nodeFromRow($0)) },
            uniquingKeysWith: { first, _ in first }
        )

        var orderedNodes: [GraphNode] = []
        for nodeId in nodeIds {
            if let node = nodeMap[nodeId] {
                orderedNodes.append(node)
            }
        }

        return orderedNodes.isEmpty ? nil : orderedNodes
    }

    // MARK: - Subgraph

    /// Extracts the complete subgraph for a given course, returning all nodes and edges
    /// that belong to that course.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - courseId: The course ID to extract the subgraph for.
    /// - Returns: A tuple of (nodes, edges) where nodes are all `GraphNode` values with
    ///   the given `course_id`, and edges are all `GraphEdge` values where both endpoints
    ///   belong to that course.
    public func subgraph(
        in db: Database,
        courseId: String
    ) throws -> (nodes: [GraphNode], edges: [GraphEdge]) {
        let nodeRows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_nodes WHERE course_id = ?",
            arguments: [courseId]
        )
        let nodes = nodeRows.map(Self.nodeFromRow)

        let edgeRows = try Row.fetchAll(
            db,
            sql: """
                SELECT e.* FROM graph_edges e
                JOIN graph_nodes sn ON sn.id = e.source_node_id
                JOIN graph_nodes tn ON tn.id = e.target_node_id
                WHERE sn.course_id = ? AND tn.course_id = ?
                """,
            arguments: [courseId, courseId]
        )
        let edges = edgeRows.map(Self.edgeFromRow)

        return (nodes: nodes, edges: edges)
    }
}
