import Foundation

// MARK: - EntityExtractor

public protocol EntityExtractor: Sendable {
    func extract(from text: String) async throws -> [ExtractedEntity]
}

// MARK: - ExtractedEntity

public struct ExtractedEntity: Sendable {
    public let text: String
    public let entityType: NodeType
    public let confidence: Double
    public let spanStart: Int
    public let spanEnd: Int
    public let metadata: [String: String]

    public init(
        text: String,
        entityType: NodeType,
        confidence: Double,
        spanStart: Int,
        spanEnd: Int,
        metadata: [String: String] = [:]
    ) {
        self.text = text
        self.entityType = entityType
        self.confidence = confidence
        self.spanStart = spanStart
        self.spanEnd = spanEnd
        self.metadata = metadata
    }
}
