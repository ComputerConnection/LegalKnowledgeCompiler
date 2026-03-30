import Foundation

// MARK: - Conversation

public struct Conversation: Identifiable, Codable, Sendable {
    public let id: String
    public var title: String?
    public var courseId: String?
    public var topicNodeId: String?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        title: String? = nil,
        courseId: String? = nil,
        topicNodeId: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.courseId = courseId
        self.topicNodeId = topicNodeId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case courseId = "course_id"
        case topicNodeId = "topic_node_id"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

// MARK: - MessageRole

public enum MessageRole: String, Sendable, Codable {
    case user
    case assistant
    case system
}

// MARK: - Message

public struct Message: Identifiable, Codable, Sendable {
    public let id: String
    public let conversationId: String
    public var role: MessageRole
    public var content: String
    public var citations: [Citation]?
    public var tokenCount: Int?
    public let createdAt: Date
    public let sequence: Int

    public init(
        id: String = UUID().uuidString,
        conversationId: String,
        role: MessageRole,
        content: String,
        citations: [Citation]? = nil,
        tokenCount: Int? = nil,
        createdAt: Date = Date(),
        sequence: Int
    ) {
        self.id = id
        self.conversationId = conversationId
        self.role = role
        self.content = content
        self.citations = citations
        self.tokenCount = tokenCount
        self.createdAt = createdAt
        self.sequence = sequence
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case conversationId = "conversation_id"
        case role
        case content
        case citations
        case tokenCount = "token_count"
        case createdAt = "created_at"
        case sequence
    }
}

// MARK: - Citation

public struct Citation: Sendable, Codable, Hashable {
    public let index: Int
    public let documentId: String
    public let documentTitle: String
    public let excerpt: String
    public let pageNumber: Int?

    public init(
        index: Int,
        documentId: String,
        documentTitle: String,
        excerpt: String,
        pageNumber: Int? = nil
    ) {
        self.index = index
        self.documentId = documentId
        self.documentTitle = documentTitle
        self.excerpt = excerpt
        self.pageNumber = pageNumber
    }

    private enum CodingKeys: String, CodingKey {
        case index
        case documentId = "document_id"
        case documentTitle = "document_title"
        case excerpt
        case pageNumber = "page_number"
    }
}
