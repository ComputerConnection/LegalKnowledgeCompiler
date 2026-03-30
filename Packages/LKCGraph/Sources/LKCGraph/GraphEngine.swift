import Foundation
import LKCCore
import LKCDB

// MARK: - GraphSubset

/// A subset of a knowledge graph containing a collection of nodes and the edges connecting them.
///
/// Returned by traversal operations such as ``GraphEngine/neighbors(of:depth:)`` and
/// ``GraphEngine/courseSubgraph(courseId:)`` to represent a localized portion of the
/// full graph.
public struct GraphSubset: Sendable {
    /// The nodes in this subset of the graph.
    public let nodes: [GraphNode]
    /// The edges connecting nodes in this subset.
    public let edges: [GraphEdge]

    public init(nodes: [GraphNode], edges: [GraphEdge]) {
        self.nodes = nodes
        self.edges = edges
    }
}

// MARK: - GraphEngine

/// The primary public API for all graph operations in the Legal Knowledge Compiler.
///
/// `GraphEngine` is the central coordinator for creating, querying, traversing, and
/// analyzing the legal knowledge graph. It delegates persistence to ``DatabaseActor``
/// and embedding generation to an ``EmbeddingProvider``.
///
/// All methods are `async` and thread-safe because the underlying ``DatabaseActor``
/// serializes writes and allows concurrent reads.
///
/// ## Usage
/// ```swift
/// let engine = GraphEngine(db: databaseActor, embeddingProvider: embeddingGenerator)
///
/// // Create a node
/// let node = GraphNode(nodeType: .concept, name: "Proximate Cause")
/// let created = try await engine.createNode(node)
///
/// // Semantic search
/// let results = try await engine.semanticSearch(query: "causation in torts")
/// ```
public final class GraphEngine: Sendable {
    private let db: DatabaseActor
    private let embeddingProvider: any EmbeddingProvider

    /// Creates a new graph engine.
    ///
    /// - Parameters:
    ///   - db: The database actor for persistence.
    ///   - embeddingProvider: The provider used to generate embedding vectors for semantic operations.
    public init(db: DatabaseActor, embeddingProvider: any EmbeddingProvider) {
        self.db = db
        self.embeddingProvider = embeddingProvider
    }

    // MARK: - Node CRUD

    /// Creates a new node in the knowledge graph.
    ///
    /// - Parameter node: The ``GraphNode`` to insert.
    /// - Returns: The inserted node.
    /// - Throws: A database error if the insert fails (e.g. duplicate primary key).
    @discardableResult
    public func createNode(_ node: GraphNode) async throws -> GraphNode {
        try await db.write { database in
            try NodeRepository().create(in: database, node: node)
        }
    }

    /// Retrieves a node by its unique identifier.
    ///
    /// - Parameter id: The node ID to look up.
    /// - Returns: The matching ``GraphNode``, or `nil` if not found.
    public func getNode(id: String) async throws -> GraphNode? {
        try await db.read { database in
            try NodeRepository().get(in: database, id: id)
        }
    }

    /// Updates an existing node in the knowledge graph.
    ///
    /// - Parameter node: The ``GraphNode`` with updated values. The `id` field identifies the row.
    /// - Throws: A database error if the update fails.
    public func updateNode(_ node: GraphNode) async throws {
        try await db.write { database in
            try NodeRepository().update(in: database, node: node)
        }
    }

    /// Deletes a node from the knowledge graph by its ID.
    ///
    /// Associated edges are removed via CASCADE in the database schema.
    ///
    /// - Parameter id: The node ID to delete.
    /// - Throws: A database error if the delete fails.
    public func deleteNode(id: String) async throws {
        try await db.write { database in
            try NodeRepository().delete(in: database, id: id)
        }
    }

    /// Finds nodes matching the given filter criteria.
    ///
    /// - Parameter filter: A ``NodeFilter`` specifying course IDs, node types, date ranges,
    ///   minimum confidence, and/or search text to filter by.
    /// - Returns: An array of matching ``GraphNode`` values.
    public func findNodes(filter: NodeFilter) async throws -> [GraphNode] {
        try await db.read { database in
            try NodeRepository().find(in: database, filter: filter)
        }
    }

    // MARK: - Edge CRUD

    /// Creates a new edge (relationship) between two nodes.
    ///
    /// - Parameter edge: The ``GraphEdge`` to insert.
    /// - Returns: The inserted edge.
    /// - Throws: A database error if the insert fails (e.g. duplicate unique constraint on
    ///   source_node_id + target_node_id + edge_type).
    @discardableResult
    public func createEdge(_ edge: GraphEdge) async throws -> GraphEdge {
        try await db.write { database in
            try EdgeRepository().create(in: database, edge: edge)
        }
    }

    /// Retrieves all edges originating from the specified node.
    ///
    /// - Parameter nodeId: The source node ID.
    /// - Returns: An array of ``GraphEdge`` values where `sourceNodeId` matches.
    public func getEdges(from nodeId: String) async throws -> [GraphEdge] {
        try await db.read { database in
            try EdgeRepository().findFromNode(in: database, nodeId: nodeId)
        }
    }

    /// Retrieves all edges pointing to the specified node.
    ///
    /// - Parameter nodeId: The target node ID.
    /// - Returns: An array of ``GraphEdge`` values where `targetNodeId` matches.
    public func getEdges(to nodeId: String) async throws -> [GraphEdge] {
        try await db.read { database in
            try EdgeRepository().findToNode(in: database, nodeId: nodeId)
        }
    }

    /// Deletes an edge from the knowledge graph by its ID.
    ///
    /// - Parameter id: The edge ID to delete.
    /// - Throws: A database error if the delete fails.
    public func deleteEdge(id: String) async throws {
        try await db.write { database in
            try EdgeRepository().delete(in: database, id: id)
        }
    }

    // MARK: - Auto-linking

    /// Automatically links extracted entities from a document to existing or new nodes in the graph.
    ///
    /// For each entity, the auto-linker:
    /// 1. Tries an exact canonical name match against existing nodes.
    /// 2. Falls back to semantic similarity using embeddings.
    /// 3. Creates edges to existing nodes or creates new nodes as needed.
    ///
    /// - Parameters:
    ///   - document: The source ``Document`` being processed.
    ///   - entities: The array of ``ExtractedEntity`` values found in the document.
    /// - Returns: A tuple of (edges created, number of new nodes created).
    public func autoLink(document: Document, entities: [ExtractedEntity]) async throws -> (edges: [GraphEdge], newNodeCount: Int) {
        let autoLinker = AutoLinker(db: db, embeddingProvider: embeddingProvider)
        return try await autoLinker.link(document: document, entities: entities)
    }

    // MARK: - Graph Traversal

    /// Returns the neighborhood of a node up to a given depth via breadth-first traversal.
    ///
    /// - Parameters:
    ///   - nodeId: The starting node ID.
    ///   - depth: The maximum traversal depth (default 1). A depth of 1 returns only
    ///     the immediate neighbors.
    /// - Returns: A ``GraphSubset`` containing the discovered nodes and edges.
    public func neighbors(of nodeId: String, depth: Int = 1) async throws -> GraphSubset {
        try await db.read { database in
            try GraphTraversal().neighbors(in: database, nodeId: nodeId, depth: depth)
        }
    }

    /// Finds the shortest path between two nodes using breadth-first search.
    ///
    /// - Parameters:
    ///   - from: The starting node ID.
    ///   - to: The destination node ID.
    /// - Returns: An ordered array of ``GraphNode`` values forming the shortest path,
    ///   or `nil` if no path exists.
    public func shortestPath(from: String, to: String) async throws -> [GraphNode]? {
        try await db.read { database in
            try GraphTraversal().shortestPath(in: database, from: from, to: to)
        }
    }

    /// Returns the full subgraph for a given course, including all nodes and edges
    /// that belong to that course.
    ///
    /// - Parameter courseId: The course ID to extract the subgraph for.
    /// - Returns: A ``GraphSubset`` containing all nodes and edges for the course.
    public func courseSubgraph(courseId: String) async throws -> GraphSubset {
        try await db.read { database in
            try GraphTraversal().subgraph(in: database, courseId: courseId)
        }
    }

    // MARK: - Search

    /// Performs a semantic (vector) search using embedding similarity.
    ///
    /// The query text is embedded using the configured ``EmbeddingProvider``, then
    /// compared against stored embeddings using cosine similarity.
    ///
    /// - Parameters:
    ///   - query: The natural-language query string.
    ///   - filter: An optional ``NodeFilter`` to restrict results.
    ///   - topK: The maximum number of results to return (default 10).
    /// - Returns: An array of ``SearchResult`` values sorted by similarity score.
    public func semanticSearch(query: String, filter: NodeFilter? = nil, topK: Int = 10) async throws -> [SearchResult] {
        let embedding = try await embeddingProvider.embed(query)
        return try await db.read { database in
            try SemanticSearchQuery().search(
                in: database,
                queryEmbedding: embedding.values,
                filter: filter,
                topK: topK
            )
        }
    }

    /// Performs a full-text search using SQLite FTS5.
    ///
    /// Queries both the `nodes_fts` and `documents_fts` virtual tables and returns
    /// merged, deduplicated results.
    ///
    /// - Parameters:
    ///   - query: The FTS5 query string (supports standard FTS5 syntax).
    ///   - filter: An optional ``NodeFilter`` to restrict results.
    /// - Returns: An array of ``SearchResult`` values sorted by FTS5 rank.
    public func fullTextSearch(query: String, filter: NodeFilter? = nil) async throws -> [SearchResult] {
        try await db.read { database in
            try SemanticSearchQuery().fullTextSearch(in: database, query: query, filter: filter)
        }
    }

    /// Performs a hybrid search combining FTS5 full-text and vector similarity results.
    ///
    /// Uses reciprocal rank fusion (RRF) to merge and re-rank results from both
    /// search modalities, providing the best of keyword and semantic matching.
    ///
    /// - Parameters:
    ///   - query: The natural-language query string.
    ///   - filter: An optional ``NodeFilter`` to restrict results.
    ///   - topK: The maximum number of results to return (default 10).
    /// - Returns: An array of ``SearchResult`` values sorted by fused score.
    public func hybridSearch(query: String, filter: NodeFilter? = nil, topK: Int = 10) async throws -> [SearchResult] {
        let embedding = try await embeddingProvider.embed(query)
        return try await db.read { database in
            try SemanticSearchQuery().hybridSearch(
                in: database,
                query: query,
                queryEmbedding: embedding.values,
                filter: filter,
                topK: topK
            )
        }
    }

    // MARK: - Analytics

    /// Computes coverage density for a course, reporting how many nodes of each type
    /// exist and their average confidence.
    ///
    /// - Parameter courseId: The course ID to analyze.
    /// - Returns: An array of ``CoverageReport`` values, one per node type that has nodes.
    public func coverageDensity(courseId: String) async throws -> [CoverageReport] {
        let analytics = GraphAnalytics(db: db)
        return try await analytics.coverageDensity(courseId: courseId)
    }

    /// Finds connections between a node and nodes in other courses, identifying
    /// cross-course conceptual links.
    ///
    /// - Parameter nodeId: The node ID to find cross-course connections for.
    /// - Returns: An array of ``CrossCourseLink`` values describing the connections.
    public func crossCourseConnections(nodeId: String) async throws -> [CrossCourseLink] {
        let analytics = GraphAnalytics(db: db)
        return try await analytics.crossCourseConnections(nodeId: nodeId)
    }
}
