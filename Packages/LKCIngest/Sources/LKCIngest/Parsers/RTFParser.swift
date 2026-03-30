import Foundation
import LKCCore

#if canImport(AppKit)
import AppKit
#endif

// MARK: - RTFParser

/// Parses Rich Text Format (`.rtf`) files using `NSAttributedString` from AppKit.
///
/// AppKit's `NSAttributedString` can read RTF data and produce a plain-text
/// representation with all formatting stripped. This parser leverages that
/// capability to extract clean text content.
///
/// ## Platform Availability
/// RTF parsing via `NSAttributedString` is only available on macOS (AppKit).
/// On other platforms, this parser throws ``LKCError/notImplemented(feature:)``.
public struct RTFParser: DocumentParser, Sendable {
    public let supportedTypes: [FileType] = [.rtf]

    public init() {}

    /// Parses an RTF file and extracts its plain text content.
    ///
    /// - Parameter url: The file URL of the RTF file to parse.
    /// - Returns: A ``ParsedDocument`` containing the extracted text, title (derived from
    ///   filename), and word count.
    /// - Throws: ``LKCError/parseError(filename:reason:)`` if the RTF file cannot be read.
    ///           ``LKCError/notImplemented(feature:)`` if AppKit is not available.
    public func parse(url: URL) async throws -> ParsedDocument {
        #if canImport(AppKit)
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Could not read RTF file: \(error.localizedDescription)"
            )
        }

        // NSAttributedString with RTF must be created on the main thread
        // for some AppKit operations, but reading from data is generally safe.
        let attributedString: NSAttributedString
        do {
            attributedString = try NSAttributedString(
                data: data,
                options: [
                    .documentType: NSAttributedString.DocumentType.rtf,
                    .characterEncoding: String.Encoding.utf8.rawValue,
                ],
                documentAttributes: nil
            )
        } catch {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Could not parse RTF content: \(error.localizedDescription)"
            )
        }

        let text = attributedString.string
        let wordCount = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        let title = url.deletingPathExtension().lastPathComponent

        return ParsedDocument(
            text: text,
            title: title,
            pageCount: nil,
            wordCount: wordCount,
            metadata: [
                "parser": "RTFParser",
            ]
        )
        #else
        throw LKCError.notImplemented(feature: "RTF parsing (AppKit not available)")
        #endif
    }
}
