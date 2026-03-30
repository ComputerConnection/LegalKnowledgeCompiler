import Foundation
import LKCCore
import LKCDB

// MARK: - AutoLinker

/// Links extracted entities from a document to existing or new nodes in the knowledge graph.
///
/// The auto-linker implements a multi-step matching strategy:
/// 1. **Exact match** -- checks for an existing node with the same canonical name.
/// 2. **Semantic match** -- if no exact match, embeds the entity text and computes
///    cosine similarity against candidate node embeddings.
///    - Similarity >= 0.9: link to the existing node with high confidence.
///    - Similarity 0.7 -- 0.9: link with lower confidence (the similarity value).
/// 3. **New node** -- if no match exceeds the 0.7 threshold, a new node is created
///    and linked to the source document.
public struct AutoLinker: Sendable {
    private let db: DatabaseActor
    private let embeddingProvider: any EmbeddingProvider

    /// The similarity threshold above which an entity is linked to an existing node
    /// with the entity's own confidence value.
    private static let highSimilarityThreshold: Double = 0.9

    /// The minimum similarity threshold for creating a lower-confidence link.
    /// Below this value, a new node is created instead.
    private static let lowSimilarityThreshold: Double = 0.7

    /// Creates a new auto-linker.
    ///
    /// - Parameters:
    ///   - db: The database actor for reading existing nodes and writing new nodes/edges.
    ///   - embeddingProvider: The provider used to generate embeddings for semantic matching.
    public init(db: DatabaseActor, embeddingProvider: any EmbeddingProvider) {
        self.db = db
        self.embeddingProvider = embeddingProvider
    }

    /// Links the given entities to the knowledge graph, creating nodes and edges as needed.
    ///
    /// For each entity extracted from the document:
    /// - If an existing node shares the same canonical name, an edge of type `.discusses`
    ///   is created from the existing node to a document-representative node.
    /// - If no exact match is found, semantic similarity is used to find the best candidate.
    /// - If no candidate exceeds the similarity threshold, a brand-new node is created.
    ///
    /// - Parameters:
    ///   - document: The source ``Document`` from which entities were extracted.
    ///   - entities: The array of ``ExtractedEntity`` values to link.
    /// - Returns: An array of ``GraphEdge`` values that were created during linking.
    public func link(document: Document, entities: [ExtractedEntity]) async throws -> (edges: [GraphEdge], newNodeCount: Int) {
        var createdEdges: [GraphEdge] = []
        var newNodeCount = 0

        // Ensure a document-representative node exists in the graph
        let docNode = GraphNode(
            id: document.id,
            nodeType: .note,
            name: document.title,
            description: nil,
            canonicalName: document.title.lowercased().trimmingCharacters(in: .whitespaces),
            sourceDocId: document.id,
            courseId: document.courseId,
            confidence: 1.0,
            metadata: nil,
            createdAt: Date(),
            updatedAt: Date()
        )

        // Create the document node if it doesn't already exist
        let existingDocNode = try await db.read { database in
            try NodeRepository().get(in: database, id: document.id)
        }
        if existingDocNode == nil {
            try await db.write { database in
                try NodeRepository().create(in: database, node: docNode)
            }
        }

        for entity in entities {
            let canonicalName = entity.text.lowercased().trimmingCharacters(in: .whitespaces)

            // Step 1: Try exact canonical name match
            let existingNodes = try await db.read { database in
                try NodeRepository().findByCanonicalName(in: database, name: canonicalName)
            }

            if let existing = existingNodes.first {
                // Link the existing node to the document node
                let edge = GraphEdge(
                    id: UUID().uuidString,
                    sourceNodeId: existing.id,
                    targetNodeId: document.id,
                    edgeType: .discusses,
                    relationSubtype: nil,
                    weight: 1.0,
                    confidence: entity.confidence,
                    sourceDocId: document.id,
                    metadata: nil,
                    createdAt: Date(),
                    updatedAt: Date()
                )
                do {
                    let created = try await db.write { database in
                        try EdgeRepository().create(in: database, edge: edge)
                    }
                    createdEdges.append(created)
                } catch {
                    // Edge may already exist due to UNIQUE constraint; skip silently
                }
                continue
            }

            // Step 2: Try semantic similarity matching
            var bestMatch: (node: GraphNode, similarity: Double)?
            do {
                let entityEmbedding = try await embeddingProvider.embed(entity.text)

                // Find candidate nodes of the same type in the same course
                let candidates = try await db.read { database in
                    try NodeRepository().findByType(in: database, type: entity.entityType)
                }

                for candidate in candidates {
                    let candidateEmbedding = try await embeddingProvider.embed(candidate.name)
                    let similarity = Double(entityEmbedding.cosineSimilarity(to: candidateEmbedding))

                    if let current = bestMatch {
                        if similarity > current.similarity {
                            bestMatch = (candidate, similarity)
                        }
                    } else if similarity >= Self.lowSimilarityThreshold {
                        bestMatch = (candidate, similarity)
                    }
                }
            } catch {
                // Embedding may not be available yet; fall through to create new node
            }

            if let match = bestMatch, match.similarity >= Self.lowSimilarityThreshold {
                // Link to the existing node with confidence based on similarity
                let edgeConfidence = match.similarity >= Self.highSimilarityThreshold
                    ? entity.confidence
                    : match.similarity

                let edge = GraphEdge(
                    id: UUID().uuidString,
                    sourceNodeId: match.node.id,
                    targetNodeId: document.id,
                    edgeType: .discusses,
                    relationSubtype: nil,
                    weight: match.similarity,
                    confidence: edgeConfidence,
                    sourceDocId: document.id,
                    metadata: ["similarity": String(format: "%.4f", match.similarity)],
                    createdAt: Date(),
                    updatedAt: Date()
                )
                do {
                    let created = try await db.write { database in
                        try EdgeRepository().create(in: database, edge: edge)
                    }
                    createdEdges.append(created)
                } catch {
                    // Edge may already exist; skip silently
                }
            } else {
                // Step 3: No match found -- create a new node and link it
                let newNode = GraphNode(
                    id: UUID().uuidString,
                    nodeType: entity.entityType,
                    name: entity.text,
                    description: nil,
                    canonicalName: canonicalName,
                    sourceDocId: document.id,
                    courseId: document.courseId,
                    confidence: entity.confidence,
                    metadata: entity.metadata,
                    createdAt: Date(),
                    updatedAt: Date()
                )

                try await db.write { database in
                    try NodeRepository().create(in: database, node: newNode)
                }
                newNodeCount += 1

                // Create an edge from the new node to the document node
                let edge = GraphEdge(
                    id: UUID().uuidString,
                    sourceNodeId: newNode.id,
                    targetNodeId: document.id,
                    edgeType: .discusses,
                    relationSubtype: nil,
                    weight: 1.0,
                    confidence: entity.confidence,
                    sourceDocId: document.id,
                    metadata: nil,
                    createdAt: Date(),
                    updatedAt: Date()
                )
                do {
                    let created = try await db.write { database in
                        try EdgeRepository().create(in: database, edge: edge)
                    }
                    createdEdges.append(created)
                } catch {
                    // Edge creation failed; continue with remaining entities
                }
            }
        }

        return (edges: createdEdges, newNodeCount: newNodeCount)
    }
}
