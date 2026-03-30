import Foundation
import GRDB
import LKCCore

/// Provides queries for outline generation, retrieving course-specific graph data
/// and resolving source documents for outline sections.
public struct OutlineQuery: Sendable {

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

    private static func documentFromRow(_ row: Row) -> Document {
        return Document(
            id: row["id"],
            courseId: row["course_id"],
            title: row["title"],
            filePath: row["file_path"],
            fileType: FileType(rawValue: row["file_type"]) ?? .txt,
            documentType: {
                if let raw: String = row["document_type"] {
                    return DocumentType(rawValue: raw)
                }
                return nil
            }(),
            contentHash: row["content_hash"],
            rawText: row["raw_text"],
            pageCount: row["page_count"],
            wordCount: row["word_count"],
            ingestedAt: stringToDate(row["ingested_at"]),
            updatedAt: stringToDate(row["updated_at"])
        )
    }

    // MARK: - Course Graph

    /// Retrieves the complete knowledge graph for a given course, suitable for
    /// outline generation.
    ///
    /// This returns all nodes belonging to the course along with all edges whose
    /// both endpoints belong to the course. The result can be used by the outline
    /// generator to determine topic structure, hierarchy, and relationships.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - courseId: The course ID to extract the graph for.
    /// - Returns: A tuple of (nodes, edges) representing the course's knowledge graph.
    public func courseGraph(
        in db: Database,
        courseId: String
    ) throws -> (nodes: [GraphNode], edges: [GraphEdge]) {
        let nodeRows = try Row.fetchAll(
            db,
            sql: """
                SELECT * FROM graph_nodes
                WHERE course_id = ?
                ORDER BY node_type, name
                """,
            arguments: [courseId]
        )
        let nodes = nodeRows.map(Self.nodeFromRow)

        let edgeRows = try Row.fetchAll(
            db,
            sql: """
                SELECT e.*
                FROM graph_edges e
                JOIN graph_nodes sn ON sn.id = e.source_node_id
                JOIN graph_nodes tn ON tn.id = e.target_node_id
                WHERE sn.course_id = ? AND tn.course_id = ?
                ORDER BY e.edge_type, e.weight DESC
                """,
            arguments: [courseId, courseId]
        )
        let edges = edgeRows.map(Self.edgeFromRow)

        return (nodes: nodes, edges: edges)
    }

    // MARK: - Section Sources

    /// Fetches the source documents referenced by a set of graph node IDs.
    ///
    /// This is used during outline generation to retrieve the original documents
    /// that contributed to the nodes forming a particular outline section. Nodes
    /// reference their source document via the `source_doc_id` foreign key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - nodeIds: An array of graph node IDs whose source documents should be fetched.
    /// - Returns: An array of distinct `Document` values referenced by the given nodes.
    ///   Documents are deduplicated even if multiple nodes reference the same document.
    public func sectionSources(
        in db: Database,
        nodeIds: [String]
    ) throws -> [Document] {
        guard !nodeIds.isEmpty else { return [] }

        let placeholders = nodeIds.map { _ in "?" }.joined(separator: ",")
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT DISTINCT d.*
                FROM documents d
                JOIN graph_nodes n ON n.source_doc_id = d.id
                WHERE n.id IN (\(placeholders))
                """,
            arguments: StatementArguments(nodeIds)
        )

        return rows.map(Self.documentFromRow)
    }
}
