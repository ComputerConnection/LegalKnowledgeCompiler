import Foundation

// MARK: - EntityMatch

public struct EntityMatch: Sendable {
    public let entity: ExtractedEntity
    public let matchedNodeId: String?
    public let similarity: Double
    public let isExactMatch: Bool

    public init(
        entity: ExtractedEntity,
        matchedNodeId: String? = nil,
        similarity: Double,
        isExactMatch: Bool
    ) {
        self.entity = entity
        self.matchedNodeId = matchedNodeId
        self.similarity = similarity
        self.isExactMatch = isExactMatch
    }
}
