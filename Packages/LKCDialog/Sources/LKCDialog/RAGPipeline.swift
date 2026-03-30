import Foundation
import LKCCore
import LKCDB
import LKCGraph

/// Retrieval-Augmented Generation pipeline for assembling context from the knowledge graph.
///
/// `RAGPipeline` performs hybrid search (combining FTS5 full-text and vector similarity)
/// via the ``GraphEngine`` to retrieve the most relevant source material for a given
/// student query. Results are optionally filtered by conversation scope (course, topic)
/// before being returned with full source attribution.
public struct RAGPipeline: Sendable {
    private let graphEngine: GraphEngine
    private let embeddingProvider: any EmbeddingProvider
    private let db: DatabaseActor

    /// Creates a new RAG pipeline.
    ///
    /// - Parameters:
    ///   - graphEngine: The graph engine for hybrid search operations.
    ///   - embeddingProvider: The provider used to embed the query for vector search.
    ///   - db: The database actor for any additional lookups.
    public init(
        graphEngine: GraphEngine,
        embeddingProvider: any EmbeddingProvider,
        db: DatabaseActor
    ) {
        self.graphEngine = graphEngine
        self.embeddingProvider = embeddingProvider
        self.db = db
    }

    /// Retrieves relevant context for a query using hybrid search.
    ///
    /// The retrieval process:
    /// 1. Embeds the query text locally via the embedding provider.
    /// 2. Performs hybrid search (FTS5 + vector similarity) through the graph engine.
    /// 3. Applies scope filters if a course or topic is specified.
    /// 4. Returns ranked results with source attribution.
    ///
    /// - Parameters:
    ///   - query: The natural-language query string from the student.
    ///   - scope: An optional ``ConversationScope`` to restrict results to a specific
    ///     course or topic.
    ///   - topK: The maximum number of results to return.
    /// - Returns: An array of ``SearchResult`` values sorted by relevance score.
    public func retrieve(
        query: String,
        scope: ConversationScope?,
        topK: Int
    ) async throws -> [SearchResult] {
        var filter: NodeFilter? = nil
        if let scope = scope {
            filter = NodeFilter(
                courseIds: scope.courseId.map { [$0] },
                nodeTypes: nil,
                dateRange: nil,
                minConfidence: nil,
                searchText: nil
            )
        }
        // Try hybrid search first; fall back to FTS-only when embeddings aren't available.
        // If FTS also fails (e.g., empty graph), return empty results so dialogue still works.
        do {
            return try await graphEngine.hybridSearch(
                query: query,
                filter: filter,
                topK: topK
            )
        } catch {
            do {
                return try await graphEngine.fullTextSearch(
                    query: query,
                    filter: filter
                )
            } catch {
                return []
            }
        }
    }
}
