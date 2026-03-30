import Foundation

// MARK: - SearchSource

public enum SearchSource: String, Sendable, Codable {
    case fts
    case vector
    case hybrid
}

// MARK: - SearchResult

public struct SearchResult: Identifiable, Sendable {
    public let id: String
    public let nodeId: String?
    public let documentId: String?
    public let title: String
    public let excerpt: String
    public let score: Double
    public let source: SearchSource

    public init(
        id: String = UUID().uuidString,
        nodeId: String? = nil,
        documentId: String? = nil,
        title: String,
        excerpt: String,
        score: Double,
        source: SearchSource
    ) {
        self.id = id
        self.nodeId = nodeId
        self.documentId = documentId
        self.title = title
        self.excerpt = excerpt
        self.score = score
        self.source = source
    }
}
