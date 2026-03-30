import Foundation
import GRDB
import LKCCore
import LKCDB
import LKCGraph

/// Pins insights from Socratic dialogue exchanges to the knowledge graph.
///
/// When a student has a productive dialogue exchange, `GraphEnrichment` allows
/// that insight to be captured as a ``NodeType/note`` node in the knowledge graph
/// and optionally linked to existing concept, rule, or case nodes via
/// ``EdgeType/relatesTo`` edges.
public struct GraphEnrichment: Sendable {
    private let db: DatabaseActor
    private let graphEngine: GraphEngine

    /// Creates a new graph enrichment handler.
    ///
    /// - Parameters:
    ///   - db: The database actor for reading message data.
    ///   - graphEngine: The graph engine for creating nodes and edges.
    public init(db: DatabaseActor, graphEngine: GraphEngine) {
        self.db = db
        self.graphEngine = graphEngine
    }

    /// Extracts insight from a message and adds it as a note node in the graph.
    ///
    /// Retrieves the message content from the database, creates a ``NodeType/note``
    /// node containing the message text, and optionally creates ``EdgeType/relatesTo``
    /// edges linking it to the specified target nodes.
    ///
    /// - Parameters:
    ///   - messageId: The ID of the message to pin as an insight.
    ///   - targetNodeIds: Optional array of graph node IDs to link the note to.
    /// - Returns: An array containing the created note ``GraphNode``.
    /// - Throws: ``LKCError/nodeNotFound(id:)`` if the message cannot be found.
    public func pinMessage(
        messageId: String,
        targetNodeIds: [String]?
    ) async throws -> [GraphNode] {
        // Fetch the message by ID
        let row = try await db.read { db in
            try Row.fetchOne(
                db,
                sql: "SELECT * FROM messages WHERE id = ?",
                arguments: [messageId]
            )
        }

        guard let row = row else {
            throw LKCError.nodeNotFound(id: messageId)
        }

        let content: String = row["content"] ?? ""

        // Create a note node from the message content
        let noteNode = GraphNode(
            id: UUID().uuidString,
            nodeType: .note,
            name: "Dialogue Insight",
            description: content,
            canonicalName: nil,
            sourceDocId: nil,
            courseId: nil,
            confidence: 1.0,
            metadata: [
                "source": "socratic_dialogue",
                "message_id": messageId,
            ],
            createdAt: Date(),
            updatedAt: Date()
        )

        let created = try await graphEngine.createNode(noteNode)
        var nodes = [created]

        // Link to target nodes if specified
        if let targetIds = targetNodeIds {
            for targetId in targetIds {
                let edge = GraphEdge(
                    id: UUID().uuidString,
                    sourceNodeId: created.id,
                    targetNodeId: targetId,
                    edgeType: .relatesTo,
                    relationSubtype: "insight_from_dialogue",
                    weight: 1.0,
                    confidence: 1.0,
                    sourceDocId: nil,
                    metadata: nil,
                    createdAt: Date(),
                    updatedAt: Date()
                )
                let _ = try await graphEngine.createEdge(edge)
            }
        }

        return nodes
    }
}
