import Foundation

// MARK: - DocumentParser

public protocol DocumentParser: Sendable {
    func parse(url: URL) async throws -> ParsedDocument
    var supportedTypes: [FileType] { get }
}

// MARK: - ParsedDocument

public struct ParsedDocument: Sendable {
    public let text: String
    public let title: String?
    public let pageCount: Int?
    public let wordCount: Int
    public let metadata: [String: String]

    public init(
        text: String,
        title: String? = nil,
        pageCount: Int? = nil,
        wordCount: Int,
        metadata: [String: String] = [:]
    ) {
        self.text = text
        self.title = title
        self.pageCount = pageCount
        self.wordCount = wordCount
        self.metadata = metadata
    }
}
