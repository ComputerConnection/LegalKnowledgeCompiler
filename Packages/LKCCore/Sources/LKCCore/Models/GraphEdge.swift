import Foundation

// MARK: - EdgeType

public enum EdgeType: String, Sendable, Codable, CaseIterable {
    case establishes
    case applies
    case discusses
    case modifies
    case distinguishes
    case belongsTo = "belongs_to"
    case relatesTo = "relates_to"
}

// MARK: - GraphEdge

public struct GraphEdge: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public var sourceNodeId: String
    public var targetNodeId: String
    public var edgeType: EdgeType
    public var relationSubtype: String?
    public var weight: Double
    public var confidence: Double
    public var sourceDocId: String?
    public var metadata: [String: String]?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        sourceNodeId: String,
        targetNodeId: String,
        edgeType: EdgeType,
        relationSubtype: String? = nil,
        weight: Double = 1.0,
        confidence: Double = 1.0,
        sourceDocId: String? = nil,
        metadata: [String: String]? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.sourceNodeId = sourceNodeId
        self.targetNodeId = targetNodeId
        self.edgeType = edgeType
        self.relationSubtype = relationSubtype
        self.weight = weight
        self.confidence = confidence
        self.sourceDocId = sourceDocId
        self.metadata = metadata
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case sourceNodeId = "source_node_id"
        case targetNodeId = "target_node_id"
        case edgeType = "edge_type"
        case relationSubtype = "relation_subtype"
        case weight
        case confidence
        case sourceDocId = "source_doc_id"
        case metadata
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}
