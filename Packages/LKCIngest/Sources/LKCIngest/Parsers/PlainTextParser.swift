import Foundation
import LKCCore

// MARK: - PlainTextParser

/// Parses plain text (`.txt`) files by reading their UTF-8 content directly.
///
/// This is the simplest parser and serves as the fallback for any file type
/// that does not have a specialized parser.
public struct PlainTextParser: DocumentParser, Sendable {
    public let supportedTypes: [FileType] = [.txt]

    public init() {}

    /// Parses a plain text file and returns its content.
    ///
    /// - Parameter url: The file URL of the text file to parse.
    /// - Returns: A ``ParsedDocument`` containing the text content, title (derived from
    ///   filename), and word count.
    /// - Throws: ``LKCError/parseError(filename:reason:)`` if the file cannot be read
    ///   as UTF-8 text.
    public func parse(url: URL) async throws -> ParsedDocument {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Could not read file as UTF-8 text: \(error.localizedDescription)"
            )
        }

        let wordCount = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        let title = url.deletingPathExtension().lastPathComponent

        return ParsedDocument(
            text: text,
            title: title,
            pageCount: nil,
            wordCount: wordCount,
            metadata: [
                "parser": "PlainTextParser",
            ]
        )
    }
}
