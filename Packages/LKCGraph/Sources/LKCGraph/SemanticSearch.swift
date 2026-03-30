import Foundation
import LKCCore
import LKCDB
import GRDB

// MARK: - SemanticSearchQuery

/// Orchestrates hybrid search combining SQLite FTS5 full-text search and brute-force
/// vector similarity search over stored embeddings.
///
/// All methods accept a GRDB `Database` connection so they can be called inside
/// ``DatabaseActor/read(_:)`` closures.
///
/// ## Search Strategies
/// - **Vector search**: Loads all embeddings from the `embeddings` table, decodes
///   the BLOB data into `[Float]`, and computes cosine similarity against the query vector.
/// - **Full-text search**: Queries the `nodes_fts` and `documents_fts` FTS5 virtual tables.
/// - **Hybrid search**: Runs both strategies and merges results using reciprocal rank fusion (RRF).
public struct SemanticSearchQuery: Sendable {

    /// The constant `k` used in reciprocal rank fusion: `score = 1 / (k + rank)`.
    /// A value of 60 is standard in the literature.
    private static let rrfK: Double = 60.0

    public init() {}

    // MARK: - Vector Search

    /// Performs a brute-force vector similarity search over all stored embeddings.
    ///
    /// Loads every embedding from the `embeddings` table, decodes the BLOB into a
    /// `[Float]` array, computes cosine similarity against the query vector, and
    /// returns the top-K results.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - queryEmbedding: The query vector to compare against.
    ///   - filter: An optional ``NodeFilter`` to restrict results by course or node type.
    ///   - topK: The maximum number of results to return.
    /// - Returns: An array of ``SearchResult`` values sorted by descending similarity.
    public func search(
        in db: Database,
        queryEmbedding: [Float],
        filter: NodeFilter?,
        topK: Int
    ) throws -> [SearchResult] {
        // Load all embeddings from the database
        let rows = try Row.fetchAll(db, sql: """
            SELECT e.id, e.source_type, e.source_id, e.chunk_text, e.embedding, e.dimensions
            FROM embeddings e
            """)

        var scored: [(id: String, sourceType: String, sourceId: String, text: String, score: Double)] = []

        for row in rows {
            let sourceType: String = row["source_type"]
            let sourceId: String = row["source_id"]
            let chunkText: String = row["chunk_text"]
            let embeddingId: String = row["id"]
            let dimensions: Int = row["dimensions"]

            guard let blobData: Data = row["embedding"] else { continue }
            guard blobData.count == dimensions * MemoryLayout<Float>.size else { continue }

            // Decode BLOB to [Float]
            let storedValues = blobData.withUnsafeBytes { buffer in
                Array(buffer.bindMemory(to: Float.self))
            }

            guard storedValues.count == queryEmbedding.count else { continue }

            let similarity = cosineSimilarity(queryEmbedding, storedValues)
            scored.append((id: embeddingId, sourceType: sourceType, sourceId: sourceId, text: chunkText, score: Double(similarity)))
        }

        // Apply node filter BEFORE sorting/truncating to ensure topK results after filtering
        if let filter = filter {
            if let minConfidence = filter.minConfidence {
                scored.removeAll { $0.score < minConfidence }
            }
            if let courseIds = filter.courseIds, !courseIds.isEmpty {
                var filtered: [(id: String, sourceType: String, sourceId: String, text: String, score: Double)] = []
                for item in scored {
                    if item.sourceType == "node" {
                        let nodeRows = try Row.fetchAll(db,
                            sql: "SELECT course_id FROM graph_nodes WHERE id = ?",
                            arguments: [item.sourceId])
                        if let nodeRow = nodeRows.first {
                            let nodeCourseId: String? = nodeRow["course_id"]
                            if let nodeCourseId, !courseIds.contains(nodeCourseId) {
                                continue
                            }
                        }
                    }
                    filtered.append(item)
                }
                scored = filtered
            }
        }

        // Sort by descending similarity and take top-K
        scored.sort { $0.score > $1.score }
        let topResults = Array(scored.prefix(topK))

        return topResults.map { item in
            let excerpt = String(item.text.prefix(300))
            return SearchResult(
                id: item.id,
                nodeId: item.sourceType == "node" ? item.sourceId : nil,
                documentId: item.sourceType == "document" ? item.sourceId : nil,
                title: item.sourceId,
                excerpt: excerpt,
                score: item.score,
                source: .vector
            )
        }
    }

    // MARK: - Full-Text Search

    /// Performs a full-text search using FTS5 on both nodes and documents.
    ///
    /// Queries the `nodes_fts` and `documents_fts` virtual tables, merges the
    /// results, deduplicates by source ID, and returns them sorted by FTS5 rank.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - query: The FTS5 query string (supports standard FTS5 syntax).
    ///   - filter: An optional ``NodeFilter`` to restrict results by course or node type.
    /// - Returns: An array of ``SearchResult`` values sorted by FTS5 rank.
    public func fullTextSearch(
        in db: Database,
        query: String,
        filter: NodeFilter?
    ) throws -> [SearchResult] {
        var results: [SearchResult] = []

        // Search nodes_fts
        let nodeResults = try searchNodesFTS(in: db, query: query, filter: filter)
        results.append(contentsOf: nodeResults)

        // Search documents_fts
        let docResults = try searchDocumentsFTS(in: db, query: query, filter: filter)
        results.append(contentsOf: docResults)

        // Sort by score descending (FTS5 rank is negative; lower = better)
        results.sort { $0.score > $1.score }

        return results
    }

    // MARK: - Hybrid Search

    /// Performs a hybrid search combining FTS5 and vector similarity using reciprocal rank fusion.
    ///
    /// Both search modalities are run independently, then their results are merged
    /// using RRF: `score(d) = sum(1 / (k + rank_i(d)))` across all ranking lists that
    /// contain document `d`.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - query: The natural-language query string.
    ///   - queryEmbedding: The query vector for similarity search.
    ///   - filter: An optional ``NodeFilter`` to restrict results.
    ///   - topK: The maximum number of results to return.
    /// - Returns: An array of ``SearchResult`` values sorted by fused RRF score.
    public func hybridSearch(
        in db: Database,
        query: String,
        queryEmbedding: [Float],
        filter: NodeFilter?,
        topK: Int
    ) throws -> [SearchResult] {
        // Run both search strategies
        let ftsResults = try fullTextSearch(in: db, query: query, filter: filter)
        let vectorResults = try search(in: db, queryEmbedding: queryEmbedding, filter: filter, topK: topK * 2)

        // Build RRF scores
        // Key: a unique identifier (nodeId or documentId or result id)
        var rrfScores: [String: Double] = [:]
        var resultMap: [String: SearchResult] = [:]

        // Score FTS results
        for (rank, result) in ftsResults.enumerated() {
            let key = resultKey(for: result)
            let score = 1.0 / (Self.rrfK + Double(rank + 1))
            rrfScores[key, default: 0.0] += score
            resultMap[key] = result
        }

        // Score vector results
        for (rank, result) in vectorResults.enumerated() {
            let key = resultKey(for: result)
            let score = 1.0 / (Self.rrfK + Double(rank + 1))
            rrfScores[key, default: 0.0] += score
            if resultMap[key] == nil {
                resultMap[key] = result
            }
        }

        // Sort by RRF score and take top-K
        let sorted = rrfScores.sorted { $0.value > $1.value }
        let topKeys = sorted.prefix(topK)

        return topKeys.compactMap { key, score in
            guard let original = resultMap[key] else { return nil }
            return SearchResult(
                id: original.id,
                nodeId: original.nodeId,
                documentId: original.documentId,
                title: original.title,
                excerpt: original.excerpt,
                score: score,
                source: .hybrid
            )
        }
    }

    // MARK: - Private Helpers

    private func searchNodesFTS(
        in db: Database,
        query: String,
        filter: NodeFilter?
    ) throws -> [SearchResult] {
        guard let sanitized = sanitizeFTSQuery(query) else { return [] }

        var sql = """
            SELECT n.id, n.name, n.description, n.course_id, n.node_type,
                   rank AS fts_rank
            FROM graph_nodes n
            JOIN nodes_fts fts ON n.rowid = fts.rowid
            WHERE nodes_fts MATCH ?
            """
        var arguments: [any DatabaseValueConvertible] = [sanitized]

        if let filter = filter {
            if let courseIds = filter.courseIds, !courseIds.isEmpty {
                let placeholders = courseIds.map { _ in "?" }.joined(separator: ", ")
                sql += " AND n.course_id IN (\(placeholders))"
                arguments.append(contentsOf: courseIds)
            }
            if let nodeTypes = filter.nodeTypes, !nodeTypes.isEmpty {
                let placeholders = nodeTypes.map { _ in "?" }.joined(separator: ", ")
                sql += " AND n.node_type IN (\(placeholders))"
                arguments.append(contentsOf: nodeTypes.map(\.rawValue))
            }
            if let minConfidence = filter.minConfidence {
                sql += " AND n.confidence >= ?"
                arguments.append(minConfidence)
            }
        }

        sql += " ORDER BY rank LIMIT 50"

        let rows = try Row.fetchAll(db, sql: sql, arguments: StatementArguments(arguments))

        return rows.map { row in
            let nodeId: String = row["id"]
            let name: String = row["name"]
            let description: String? = row["description"]
            let ftsRank: Double = row["fts_rank"] ?? 0.0

            return SearchResult(
                id: UUID().uuidString,
                nodeId: nodeId,
                documentId: nil,
                title: name,
                excerpt: description ?? "",
                score: -ftsRank, // FTS5 rank is negative; negate so higher = better
                source: .fts
            )
        }
    }

    private func searchDocumentsFTS(
        in db: Database,
        query: String,
        filter: NodeFilter?
    ) throws -> [SearchResult] {
        guard let sanitized = sanitizeFTSQuery(query) else { return [] }

        var sql = """
            SELECT d.id, d.title, d.raw_text, d.course_id,
                   rank AS fts_rank
            FROM documents d
            JOIN documents_fts fts ON d.rowid = fts.rowid
            WHERE documents_fts MATCH ?
            """
        var arguments: [any DatabaseValueConvertible] = [sanitized]

        if let filter = filter {
            if let courseIds = filter.courseIds, !courseIds.isEmpty {
                let placeholders = courseIds.map { _ in "?" }.joined(separator: ", ")
                sql += " AND d.course_id IN (\(placeholders))"
                arguments.append(contentsOf: courseIds)
            }
        }

        sql += " ORDER BY rank LIMIT 50"

        let rows = try Row.fetchAll(db, sql: sql, arguments: StatementArguments(arguments))

        return rows.map { row in
            let docId: String = row["id"]
            let title: String = row["title"]
            let rawText: String? = row["raw_text"]
            let ftsRank: Double = row["fts_rank"] ?? 0.0

            let excerpt = String((rawText ?? "").prefix(300))

            return SearchResult(
                id: UUID().uuidString,
                nodeId: nil,
                documentId: docId,
                title: title,
                excerpt: excerpt,
                score: -ftsRank,
                source: .fts
            )
        }
    }

    /// Generates a stable key for a search result for deduplication in RRF.
    private func resultKey(for result: SearchResult) -> String {
        if let nodeId = result.nodeId {
            return "node:\(nodeId)"
        }
        if let documentId = result.documentId {
            return "doc:\(documentId)"
        }
        return result.id
    }

    /// Sanitizes user input for safe use in FTS5 MATCH queries.
    ///
    /// Strips FTS5 metacharacters (`*`, `^`, `"`, `(`, `)`) and boolean operators
    /// (AND, OR, NOT, NEAR), then wraps each remaining word in double quotes for
    /// literal matching. Returns `nil` if no searchable terms remain.
    private func sanitizeFTSQuery(_ query: String) -> String? {
        let stripped = query.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar) ||
            CharacterSet.whitespaces.contains(scalar)
        }
        let cleaned = String(stripped)

        let ftsOperators: Set<String> = ["AND", "OR", "NOT", "NEAR"]
        let words = cleaned.split(separator: " ")
            .map(String.init)
            .filter { !ftsOperators.contains($0.uppercased()) }
            .filter { !$0.isEmpty }

        guard !words.isEmpty else { return nil }
        return words.map { "\"\($0)\"" }.joined(separator: " ")
    }

    /// Computes cosine similarity between two float arrays.
    private func cosineSimilarity(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0.0 }

        var dotProduct: Float = 0.0
        var magnitudeA: Float = 0.0
        var magnitudeB: Float = 0.0

        for i in 0..<a.count {
            dotProduct += a[i] * b[i]
            magnitudeA += a[i] * a[i]
            magnitudeB += b[i] * b[i]
        }

        let denominator = sqrtf(magnitudeA) * sqrtf(magnitudeB)
        guard denominator > 0 else { return 0.0 }

        return dotProduct / denominator
    }
}
