import Foundation

// MARK: - FileType

public enum FileType: String, Sendable, Codable {
    case pdf
    case docx
    case md
    case txt
    case rtf
}

// MARK: - DocumentType

public enum DocumentType: String, Sendable, Codable {
    case caseBrief = "case_brief"
    case classNotes = "class_notes"
    case outline
    case syllabus
    case reading
    case unknown
}

// MARK: - Document

public struct Document: Identifiable, Codable, Sendable {
    public let id: String
    public var courseId: String?
    public var title: String
    public var filePath: String
    public var fileType: FileType
    public var documentType: DocumentType?
    public var contentHash: String
    public var rawText: String?
    public var pageCount: Int?
    public var wordCount: Int?
    public let ingestedAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        courseId: String? = nil,
        title: String,
        filePath: String,
        fileType: FileType,
        documentType: DocumentType? = nil,
        contentHash: String,
        rawText: String? = nil,
        pageCount: Int? = nil,
        wordCount: Int? = nil,
        ingestedAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.courseId = courseId
        self.title = title
        self.filePath = filePath
        self.fileType = fileType
        self.documentType = documentType
        self.contentHash = contentHash
        self.rawText = rawText
        self.pageCount = pageCount
        self.wordCount = wordCount
        self.ingestedAt = ingestedAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case courseId = "course_id"
        case title
        case filePath = "file_path"
        case fileType = "file_type"
        case documentType = "document_type"
        case contentHash = "content_hash"
        case rawText = "raw_text"
        case pageCount = "page_count"
        case wordCount = "word_count"
        case ingestedAt = "ingested_at"
        case updatedAt = "updated_at"
    }
}
