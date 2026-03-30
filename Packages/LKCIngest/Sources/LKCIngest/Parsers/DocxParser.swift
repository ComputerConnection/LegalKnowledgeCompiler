import Foundation
import LKCCore
import ZIPFoundation

// MARK: - DocxParser

/// Parses Microsoft Word `.docx` files by extracting text from the underlying XML.
///
/// A DOCX file is a ZIP archive containing Office Open XML. The main document body
/// is stored at `word/document.xml`. This parser extracts that XML, strips all
/// tags to recover the raw text content, and normalizes whitespace.
///
/// ## Limitations
/// - Does not preserve formatting, images, tables, or headers/footers.
/// - Only extracts text from the main document body (`word/document.xml`).
///   Footnotes, endnotes, and comments in separate XML parts are not included.
public struct DocxParser: DocumentParser, Sendable {
    public let supportedTypes: [FileType] = [.docx]

    public init() {}

    /// Parses a DOCX file and extracts its text content.
    ///
    /// - Parameter url: The file URL of the DOCX file to parse.
    /// - Returns: A ``ParsedDocument`` containing the extracted text, title (derived from
    ///   filename), and word count.
    /// - Throws: ``LKCError/parseError(filename:reason:)`` if the file is not a valid
    ///   DOCX archive or if the `word/document.xml` entry is missing.
    public func parse(url: URL) async throws -> ParsedDocument {
        guard let archive = Archive(url: url, accessMode: .read) else {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Not a valid DOCX file. The file could not be opened as a ZIP archive."
            )
        }

        guard let entry = archive["word/document.xml"] else {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Missing word/document.xml entry. This may not be a valid DOCX file."
            )
        }

        var xmlData = Data()
        let _ = try archive.extract(entry) { data in
            xmlData.append(data)
        }

        guard let xmlString = String(data: xmlData, encoding: .utf8) else {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Could not decode document.xml as UTF-8 text."
            )
        }

        // Extract text content by stripping XML tags.
        // This is a simple approach that works for most DOCX files.
        // A full XML parser could be used for more precise extraction.
        let text = stripXMLTags(xmlString)
        let wordCount = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        let title = url.deletingPathExtension().lastPathComponent

        return ParsedDocument(
            text: text,
            title: title,
            pageCount: nil,
            wordCount: wordCount,
            metadata: [
                "parser": "DocxParser",
            ]
        )
    }

    // MARK: - Private Helpers

    /// Strips XML/HTML tags from a string and normalizes whitespace.
    ///
    /// - Parameter xml: The raw XML string.
    /// - Returns: A plain-text string with all tags removed and whitespace normalized.
    private func stripXMLTags(_ xml: String) -> String {
        // Replace paragraph and line break tags with newlines for readability
        var result = xml
        result = result.replacingOccurrences(
            of: "<w:p[^>]*>",
            with: "\n",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: "<w:br[^>]*/>",
            with: "\n",
            options: .regularExpression
        )

        // Strip all remaining XML tags
        result = result.replacingOccurrences(
            of: "<[^>]+>",
            with: " ",
            options: .regularExpression
        )

        // Normalize whitespace (collapse multiple spaces, preserve newlines)
        result = result.replacingOccurrences(
            of: "[^\\S\n]+",
            with: " ",
            options: .regularExpression
        )

        // Collapse multiple blank lines
        result = result.replacingOccurrences(
            of: "\n{3,}",
            with: "\n\n",
            options: .regularExpression
        )

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
