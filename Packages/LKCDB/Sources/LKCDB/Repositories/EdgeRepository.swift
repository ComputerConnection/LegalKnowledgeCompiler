import Foundation
import GRDB
import LKCCore

/// Repository for CRUD operations on the `graph_edges` table.
///
/// All methods accept a GRDB `Database` connection parameter so they can be
/// called inside `DatabaseActor.read` or `DatabaseActor.write` closures.
public struct EdgeRepository: Sendable {

    public init() {}

    // MARK: - Date Formatting

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func dateToString(_ date: Date) -> String {
        iso8601Formatter.string(from: date)
    }

    private static func stringToDate(_ string: String) -> Date {
        iso8601Formatter.date(from: string) ?? Date()
    }

    // MARK: - Row Mapping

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

    private static func metadataToString(_ metadata: [String: String]?) -> String? {
        guard let metadata else { return nil }
        guard let data = try? JSONEncoder().encode(metadata) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - CRUD

    /// Inserts a new graph edge into the database.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - edge: The `GraphEdge` to insert.
    /// - Returns: The inserted `GraphEdge` (unchanged).
    /// - Throws: A `DatabaseError` if the insert fails (e.g. duplicate unique constraint).
    @discardableResult
    public func create(in db: Database, edge: GraphEdge) throws -> GraphEdge {
        try db.execute(
            sql: """
                INSERT INTO graph_edges
                    (id, source_node_id, target_node_id, edge_type, relation_subtype,
                     weight, confidence, source_doc_id, metadata, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                edge.id,
                edge.sourceNodeId,
                edge.targetNodeId,
                edge.edgeType.rawValue,
                edge.relationSubtype,
                edge.weight,
                edge.confidence,
                edge.sourceDocId,
                Self.metadataToString(edge.metadata),
                Self.dateToString(edge.createdAt),
                Self.dateToString(edge.updatedAt),
            ]
        )
        return edge
    }

    /// Fetches a graph edge by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The edge ID to look up.
    /// - Returns: The matching `GraphEdge`, or `nil` if not found.
    public func get(in db: Database, id: String) throws -> GraphEdge? {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_edges WHERE id = ?",
            arguments: [id]
        )
        return rows.first.map(Self.edgeFromRow)
    }

    /// Deletes a graph edge by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The edge ID to delete.
    /// - Throws: A `DatabaseError` if the delete fails.
    public func delete(in db: Database, id: String) throws {
        try db.execute(
            sql: "DELETE FROM graph_edges WHERE id = ?",
            arguments: [id]
        )
    }

    // MARK: - Queries

    /// Finds all edges originating from a given node.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - nodeId: The source node ID.
    /// - Returns: An array of `GraphEdge` values where `source_node_id` matches.
    public func findFromNode(in db: Database, nodeId: String) throws -> [GraphEdge] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_edges WHERE source_node_id = ?",
            arguments: [nodeId]
        )
        return rows.map(Self.edgeFromRow)
    }

    /// Finds all edges pointing to a given node.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - nodeId: The target node ID.
    /// - Returns: An array of `GraphEdge` values where `target_node_id` matches.
    public func findToNode(in db: Database, nodeId: String) throws -> [GraphEdge] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_edges WHERE target_node_id = ?",
            arguments: [nodeId]
        )
        return rows.map(Self.edgeFromRow)
    }

    /// Finds all edges of a given type.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - edgeType: The `EdgeType` to filter by.
    /// - Returns: An array of matching `GraphEdge` values.
    public func findByType(in db: Database, edgeType: EdgeType) throws -> [GraphEdge] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_edges WHERE edge_type = ?",
            arguments: [edgeType.rawValue]
        )
        return rows.map(Self.edgeFromRow)
    }
}
