import Foundation
import GRDB
import LKCCore

/// Repository for CRUD operations on the `graph_nodes` table.
///
/// All methods accept a GRDB `Database` connection parameter so they can be
/// called inside `DatabaseActor.read` or `DatabaseActor.write` closures.
public struct NodeRepository: Sendable {

    public init() {}

    // MARK: - Date Formatting

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    public static func dateToString(_ date: Date) -> String {
        iso8601Formatter.string(from: date)
    }

    public static func stringToDate(_ string: String) -> Date {
        iso8601Formatter.date(from: string) ?? Date()
    }

    // MARK: - Row Mapping

    public static func nodeFromRow(_ row: Row) -> GraphNode {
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

    private static func metadataToString(_ metadata: [String: String]?) -> String? {
        guard let metadata else { return nil }
        guard let data = try? JSONEncoder().encode(metadata) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - CRUD

    /// Inserts a new graph node into the database.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - node: The `GraphNode` to insert.
    /// - Returns: The inserted `GraphNode` (unchanged).
    /// - Throws: A `DatabaseError` if the insert fails (e.g. duplicate primary key).
    @discardableResult
    public func create(in db: Database, node: GraphNode) throws -> GraphNode {
        try db.execute(
            sql: """
                INSERT INTO graph_nodes
                    (id, node_type, name, description, canonical_name, source_doc_id,
                     course_id, confidence, metadata, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                node.id,
                node.nodeType.rawValue,
                node.name,
                node.description,
                node.canonicalName,
                node.sourceDocId,
                node.courseId,
                node.confidence,
                Self.metadataToString(node.metadata),
                Self.dateToString(node.createdAt),
                Self.dateToString(node.updatedAt),
            ]
        )
        return node
    }

    /// Fetches a graph node by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The node ID to look up.
    /// - Returns: The matching `GraphNode`, or `nil` if not found.
    public func get(in db: Database, id: String) throws -> GraphNode? {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_nodes WHERE id = ?",
            arguments: [id]
        )
        return rows.first.map(Self.nodeFromRow)
    }

    /// Updates an existing graph node.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - node: The `GraphNode` with updated values. The `id` field identifies which row to update.
    /// - Throws: A `DatabaseError` if the update fails.
    public func update(in db: Database, node: GraphNode) throws {
        try db.execute(
            sql: """
                UPDATE graph_nodes SET
                    node_type = ?, name = ?, description = ?, canonical_name = ?,
                    source_doc_id = ?, course_id = ?, confidence = ?, metadata = ?,
                    updated_at = ?
                WHERE id = ?
                """,
            arguments: [
                node.nodeType.rawValue,
                node.name,
                node.description,
                node.canonicalName,
                node.sourceDocId,
                node.courseId,
                node.confidence,
                Self.metadataToString(node.metadata),
                Self.dateToString(node.updatedAt),
                node.id,
            ]
        )
    }

    /// Deletes a graph node by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The node ID to delete.
    /// - Throws: A `DatabaseError` if the delete fails.
    public func delete(in db: Database, id: String) throws {
        try db.execute(
            sql: "DELETE FROM graph_nodes WHERE id = ?",
            arguments: [id]
        )
    }

    // MARK: - Queries

    /// Finds all graph nodes belonging to a given course.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - courseId: The course ID to filter by.
    /// - Returns: An array of matching `GraphNode` values.
    public func findByCourse(in db: Database, courseId: String) throws -> [GraphNode] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_nodes WHERE course_id = ?",
            arguments: [courseId]
        )
        return rows.map(Self.nodeFromRow)
    }

    /// Finds all graph nodes of a given type.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - type: The `NodeType` to filter by.
    /// - Returns: An array of matching `GraphNode` values.
    public func findByType(in db: Database, type: NodeType) throws -> [GraphNode] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_nodes WHERE node_type = ?",
            arguments: [type.rawValue]
        )
        return rows.map(Self.nodeFromRow)
    }

    /// Finds all graph nodes originating from a given source document.
    public func findBySourceDoc(in db: Database, documentId: String) throws -> [GraphNode] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_nodes WHERE source_doc_id = ? ORDER BY name",
            arguments: [documentId]
        )
        return rows.map(Self.nodeFromRow)
    }

    /// Finds all graph nodes with a given canonical name.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - name: The canonical name to search for.
    /// - Returns: An array of matching `GraphNode` values.
    public func findByCanonicalName(in db: Database, name: String) throws -> [GraphNode] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM graph_nodes WHERE canonical_name = ?",
            arguments: [name]
        )
        return rows.map(Self.nodeFromRow)
    }
}
