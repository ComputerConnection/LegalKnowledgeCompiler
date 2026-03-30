import Foundation

// MARK: - Outline

public struct Outline: Identifiable, Codable, Sendable {
    public let id: String
    public let courseId: String
    public var version: Int
    public let generatedAt: Date
    public var isCurrent: Bool

    public init(
        id: String = UUID().uuidString,
        courseId: String,
        version: Int = 1,
        generatedAt: Date = Date(),
        isCurrent: Bool = true
    ) {
        self.id = id
        self.courseId = courseId
        self.version = version
        self.generatedAt = generatedAt
        self.isCurrent = isCurrent
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case courseId = "course_id"
        case version
        case generatedAt = "generated_at"
        case isCurrent = "is_current"
    }
}

// MARK: - ContentSource

public enum ContentSource: String, Sendable, Codable {
    case generated
    case manual
    case mixed
}

// MARK: - OutlineSection

public struct OutlineSection: Identifiable, Codable, Sendable {
    public let id: String
    public let outlineId: String
    public var parentId: String?
    public var title: String
    public var content: String?
    public var contentSource: ContentSource
    public var sortOrder: Int
    public var depth: Int
    public var sourceNodeIds: [String]?
    public var gapFlag: Bool
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        outlineId: String,
        parentId: String? = nil,
        title: String,
        content: String? = nil,
        contentSource: ContentSource,
        sortOrder: Int,
        depth: Int = 0,
        sourceNodeIds: [String]? = nil,
        gapFlag: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.outlineId = outlineId
        self.parentId = parentId
        self.title = title
        self.content = content
        self.contentSource = contentSource
        self.sortOrder = sortOrder
        self.depth = depth
        self.sourceNodeIds = sourceNodeIds
        self.gapFlag = gapFlag
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case outlineId = "outline_id"
        case parentId = "parent_id"
        case title
        case content
        case contentSource = "content_source"
        case sortOrder = "sort_order"
        case depth
        case sourceNodeIds = "source_node_ids"
        case gapFlag = "gap_flag"
        case updatedAt = "updated_at"
    }
}
