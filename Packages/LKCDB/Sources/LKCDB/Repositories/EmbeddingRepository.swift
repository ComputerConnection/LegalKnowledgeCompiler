import Foundation
import GRDB
import LKCCore

/// A single result from an embedding similarity search.
public struct EmbeddingSearchResult: Sendable {
    /// The ID of the source entity (document, node, or chunk).
    public let sourceId: String
    /// The type of the source entity.
    public let sourceType: String
    /// The index of the chunk within the source.
    public let chunkIndex: Int
    /// The text content of the chunk.
    public let chunkText: String
    /// The cosine similarity score between 0.0 and 1.0.
    public let score: Float

    public init(sourceId: String, sourceType: String, chunkIndex: Int, chunkText: String, score: Float) {
        self.sourceId = sourceId
        self.sourceType = sourceType
        self.chunkIndex = chunkIndex
        self.chunkText = chunkText
        self.score = score
    }
}

/// Repository for CRUD operations on the `embeddings` table, including brute-force
/// vector similarity search.
///
/// Embeddings are stored as BLOB columns containing packed `Float` arrays.
/// All methods accept a GRDB `Database` connection parameter so they can be
/// called inside `DatabaseActor.read` or `DatabaseActor.write` closures.
public struct EmbeddingRepository: Sendable {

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

    // MARK: - Float Array <-> BLOB Conversion

    /// Converts a `[Float]` array into a `Data` blob for storage.
    private static func floatsToData(_ floats: [Float]) -> Data {
        return floats.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }
    }

    /// Converts a `Data` blob back into a `[Float]` array.
    private static func dataToFloats(_ data: Data) -> [Float] {
        let count = data.count / MemoryLayout<Float>.size
        return data.withUnsafeBytes { raw in
            let buffer = raw.bindMemory(to: Float.self)
            return Array(buffer.prefix(count))
        }
    }

    // MARK: - Store

    /// Stores an embedding vector in the database.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: A unique identifier for this embedding record.
    ///   - sourceType: The type of the source entity (`"document"`, `"node"`, or `"chunk"`).
    ///   - sourceId: The ID of the source entity.
    ///   - chunkIndex: The zero-based index of this chunk within the source. Defaults to 0.
    ///   - chunkText: The text content corresponding to this embedding.
    ///   - embedding: The embedding vector as an array of floats.
    ///   - modelId: The identifier of the model that produced the embedding.
    ///   - createdAt: The creation timestamp. Defaults to now.
    /// - Throws: A `DatabaseError` if the insert fails.
    public func store(
        in db: Database,
        id: String,
        sourceType: String,
        sourceId: String,
        chunkIndex: Int = 0,
        chunkText: String,
        embedding: [Float],
        modelId: String,
        createdAt: Date = Date()
    ) throws {
        let embeddingData = Self.floatsToData(embedding)
        try db.execute(
            sql: """
                INSERT INTO embeddings
                    (id, source_type, source_id, chunk_index, chunk_text,
                     embedding, model_id, dimensions, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                id,
                sourceType,
                sourceId,
                chunkIndex,
                chunkText,
                embeddingData,
                modelId,
                embedding.count,
                Self.dateToString(createdAt),
            ]
        )
    }

    /// Fetches an embedding record by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The embedding ID to look up.
    /// - Returns: A tuple of (vector, sourceId, sourceType, chunkText), or `nil` if not found.
    public func get(
        in db: Database,
        id: String
    ) throws -> (vector: [Float], sourceId: String, sourceType: String, chunkText: String)? {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM embeddings WHERE id = ?",
            arguments: [id]
        )
        guard let row = rows.first else { return nil }
        let embeddingData: Data = row["embedding"]
        return (
            vector: Self.dataToFloats(embeddingData),
            sourceId: row["source_id"],
            sourceType: row["source_type"],
            chunkText: row["chunk_text"]
        )
    }

    /// Deletes an embedding record by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The embedding ID to delete.
    /// - Throws: A `DatabaseError` if the delete fails.
    public func delete(in db: Database, id: String) throws {
        try db.execute(
            sql: "DELETE FROM embeddings WHERE id = ?",
            arguments: [id]
        )
    }

    // MARK: - Queries

    /// Finds all embeddings associated with a given source entity.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - sourceType: The source type to filter by (`"document"`, `"node"`, or `"chunk"`).
    ///   - sourceId: The source ID to filter by.
    /// - Returns: An array of tuples containing (id, chunkIndex, vector, chunkText) for each match,
    ///   ordered by chunk index.
    public func findBySource(
        in db: Database,
        sourceType: String,
        sourceId: String
    ) throws -> [(id: String, chunkIndex: Int, vector: [Float], chunkText: String)] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT * FROM embeddings
                WHERE source_type = ? AND source_id = ?
                ORDER BY chunk_index ASC
                """,
            arguments: [sourceType, sourceId]
        )
        return rows.map { row in
            let embeddingData: Data = row["embedding"]
            return (
                id: row["id"] as String,
                chunkIndex: row["chunk_index"] as Int,
                vector: Self.dataToFloats(embeddingData),
                chunkText: row["chunk_text"] as String
            )
        }
    }

    /// Performs a brute-force cosine similarity search across all stored embeddings.
    ///
    /// This loads all embeddings into memory and computes cosine similarity against the
    /// query vector. For large datasets, consider switching to an approximate nearest
    /// neighbor (ANN) index.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - query: The query embedding vector as an array of floats.
    ///   - topK: The maximum number of results to return.
    /// - Returns: An array of `EmbeddingSearchResult` sorted by descending similarity score,
    ///   containing at most `topK` elements.
    public func bruteForceSearch(
        in db: Database,
        query: [Float],
        topK: Int
    ) throws -> [EmbeddingSearchResult] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT id, source_type, source_id, chunk_index, chunk_text, embedding FROM embeddings"
        )

        let queryVector = EmbeddingVector(values: query)

        var results: [EmbeddingSearchResult] = []
        results.reserveCapacity(rows.count)

        for row in rows {
            let embeddingData: Data = row["embedding"]
            let storedVector = EmbeddingVector(values: Self.dataToFloats(embeddingData))
            let score = queryVector.cosineSimilarity(to: storedVector)

            let result = EmbeddingSearchResult(
                sourceId: row["source_id"],
                sourceType: row["source_type"],
                chunkIndex: row["chunk_index"],
                chunkText: row["chunk_text"],
                score: score
            )
            results.append(result)
        }

        results.sort { $0.score > $1.score }
        return Array(results.prefix(topK))
    }
}
