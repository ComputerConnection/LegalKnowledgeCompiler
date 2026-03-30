import Foundation
import GRDB
import LKCCore

/// Filter criteria for narrowing search results by node properties.
public struct NodeFilter: Sendable {
    /// If set, only return results matching this node type.
    public var nodeType: NodeType?
    /// If set, only return results belonging to this course.
    public var courseId: String?

    public init(nodeType: NodeType? = nil, courseId: String? = nil) {
        self.nodeType = nodeType
        self.courseId = courseId
    }
}

/// A single hybrid search result combining FTS5 and vector similarity scores.
public struct SearchResult: Sendable {
    /// The matching graph node.
    public let node: GraphNode
    /// The FTS5 relevance score (lower is more relevant; 0 if no FTS match).
    public let ftsScore: Double
    /// The cosine similarity score (higher is more similar; 0 if no embedding match).
    public let vectorScore: Float
    /// The combined hybrid score used for ranking.
    public let combinedScore: Double

    public init(node: GraphNode, ftsScore: Double, vectorScore: Float, combinedScore: Double) {
        self.node = node
        self.ftsScore = ftsScore
        self.vectorScore = vectorScore
        self.combinedScore = combinedScore
    }
}

/// Provides hybrid search combining FTS5 full-text search with vector similarity.
///
/// When both a text query and a query embedding are provided, results are scored
/// using a weighted combination of FTS5 rank and cosine similarity. When only one
/// signal is available, results are ranked by that signal alone.
public struct SemanticSearch: Sendable {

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

    // MARK: - Float Array <-> BLOB Conversion

    private static func dataToFloats(_ data: Data) -> [Float] {
        let count = data.count / MemoryLayout<Float>.size
        return data.withUnsafeBytes { raw in
            let buffer = raw.bindMemory(to: Float.self)
            return Array(buffer.prefix(count))
        }
    }

    // MARK: - Hybrid Search

    /// Performs a hybrid search combining FTS5 text matching with optional vector similarity.
    ///
    /// The search works as follows:
    /// 1. If a text query is provided, FTS5 is used to find matching nodes via `nodes_fts`.
    /// 2. If a query embedding is provided, cosine similarity is computed against all
    ///    node embeddings in the `embeddings` table.
    /// 3. Results from both signals are merged. Nodes appearing in both result sets
    ///    receive a combined score using the formula:
    ///    `combinedScore = (ftsWeight * normalizedFtsScore) + (vectorWeight * vectorScore)`
    /// 4. An optional `NodeFilter` can restrict results by node type and/or course.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - query: The text query string for FTS5 matching. Pass an empty string to skip FTS.
    ///   - queryEmbedding: An optional embedding vector for similarity search.
    ///   - filter: An optional `NodeFilter` to restrict results.
    ///   - topK: The maximum number of results to return. Defaults to 20.
    ///   - ftsWeight: The weight for the FTS5 score component. Defaults to 0.4.
    ///   - vectorWeight: The weight for the vector similarity component. Defaults to 0.6.
    /// - Returns: An array of `SearchResult` sorted by descending combined score.
    public func hybridSearch(
        in db: Database,
        query: String,
        queryEmbedding: [Float]? = nil,
        filter: NodeFilter? = nil,
        topK: Int = 20,
        ftsWeight: Double = 0.4,
        vectorWeight: Double = 0.6
    ) throws -> [SearchResult] {

        // Dictionary to accumulate scores: nodeId -> (ftsScore, vectorScore, node)
        var scoreMap: [String: (ftsScore: Double, vectorScore: Float, node: GraphNode)] = [:]

        // Step 1: FTS5 search on nodes_fts
        if !query.isEmpty {
            var ftsSQL = """
                SELECT n.*, fts.rank AS fts_rank
                FROM graph_nodes n
                JOIN nodes_fts fts ON n.rowid = fts.rowid
                WHERE nodes_fts MATCH ?
                """
            var ftsArguments: [DatabaseValueConvertible?] = [query]

            if let nodeType = filter?.nodeType {
                ftsSQL += " AND n.node_type = ?"
                ftsArguments.append(nodeType.rawValue)
            }
            if let courseId = filter?.courseId {
                ftsSQL += " AND n.course_id = ?"
                ftsArguments.append(courseId)
            }

            ftsSQL += " ORDER BY fts.rank LIMIT ?"
            ftsArguments.append(topK * 2)  // Fetch extra to allow merging with vector results

            let ftsRows = try Row.fetchAll(
                db,
                sql: ftsSQL,
                arguments: StatementArguments(ftsArguments)
            )

            for row in ftsRows {
                let node = Self.nodeFromRow(row)
                let ftsRank: Double = row["fts_rank"] ?? 0.0
                // FTS5 rank is negative (more negative = more relevant), normalize to 0..1
                // by using abs and inverting so higher = better
                let normalizedFts = ftsRank == 0 ? 0.0 : 1.0 / (1.0 + abs(ftsRank))
                scoreMap[node.id] = (ftsScore: normalizedFts, vectorScore: 0.0, node: node)
            }
        }

        // Step 2: Vector similarity search on embeddings for nodes
        if let queryEmbedding {
            let queryVector = EmbeddingVector(values: queryEmbedding)

            var embSQL = """
                SELECT emb.source_id, emb.embedding
                FROM embeddings emb
                WHERE emb.source_type = 'node'
                """
            var embArguments: [DatabaseValueConvertible?] = []

            // If we have a filter, we need to join with graph_nodes
            if filter?.nodeType != nil || filter?.courseId != nil {
                embSQL = """
                    SELECT emb.source_id, emb.embedding
                    FROM embeddings emb
                    JOIN graph_nodes n ON n.id = emb.source_id
                    WHERE emb.source_type = 'node'
                    """
                if let nodeType = filter?.nodeType {
                    embSQL += " AND n.node_type = ?"
                    embArguments.append(nodeType.rawValue)
                }
                if let courseId = filter?.courseId {
                    embSQL += " AND n.course_id = ?"
                    embArguments.append(courseId)
                }
            }

            let embRows = try Row.fetchAll(
                db,
                sql: embSQL,
                arguments: StatementArguments(embArguments)
            )

            for row in embRows {
                let sourceId: String = row["source_id"]
                let embeddingData: Data = row["embedding"]
                let storedVector = EmbeddingVector(values: Self.dataToFloats(embeddingData))
                let similarity = queryVector.cosineSimilarity(to: storedVector)

                if var existing = scoreMap[sourceId] {
                    existing.vectorScore = max(existing.vectorScore, similarity)
                    scoreMap[sourceId] = existing
                } else {
                    // We need to fetch the node
                    let nodeRows = try Row.fetchAll(
                        db,
                        sql: "SELECT * FROM graph_nodes WHERE id = ?",
                        arguments: [sourceId]
                    )
                    if let nodeRow = nodeRows.first {
                        let node = Self.nodeFromRow(nodeRow)
                        scoreMap[sourceId] = (ftsScore: 0.0, vectorScore: similarity, node: node)
                    }
                }
            }
        }

        // Step 3: Compute combined scores and sort
        var results: [SearchResult] = scoreMap.values.map { entry in
            let combined = (ftsWeight * entry.ftsScore) + (vectorWeight * Double(entry.vectorScore))
            return SearchResult(
                node: entry.node,
                ftsScore: entry.ftsScore,
                vectorScore: entry.vectorScore,
                combinedScore: combined
            )
        }

        results.sort { $0.combinedScore > $1.combinedScore }
        return Array(results.prefix(topK))
    }
}
