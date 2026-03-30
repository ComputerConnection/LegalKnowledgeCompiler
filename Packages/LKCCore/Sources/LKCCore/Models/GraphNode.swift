import Foundation

// MARK: - NodeType

public enum NodeType: String, Sendable, Codable, CaseIterable {
    case concept
    case rule
    case case_ = "case"
    case course
    case note
    case statute
}

// MARK: - GraphNode

public struct GraphNode: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public var nodeType: NodeType
    public var name: String
    public var description: String?
    public var canonicalName: String?
    public var sourceDocId: String?
    public var courseId: String?
    public var confidence: Double
    public var metadata: [String: String]?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        nodeType: NodeType,
        name: String,
        description: String? = nil,
        canonicalName: String? = nil,
        sourceDocId: String? = nil,
        courseId: String? = nil,
        confidence: Double = 1.0,
        metadata: [String: String]? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.nodeType = nodeType
        self.name = name
        self.description = description
        self.canonicalName = canonicalName
        self.sourceDocId = sourceDocId
        self.courseId = courseId
        self.confidence = confidence
        self.metadata = metadata
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case nodeType = "node_type"
        case name
        case description
        case canonicalName = "canonical_name"
        case sourceDocId = "source_doc_id"
        case courseId = "course_id"
        case confidence
        case metadata
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}
