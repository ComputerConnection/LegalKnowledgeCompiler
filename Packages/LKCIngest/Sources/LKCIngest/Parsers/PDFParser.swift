import Foundation
import LKCCore

#if canImport(PDFKit)
import PDFKit
#endif

// MARK: - PDFParser

/// Parses PDF files by extracting text content from each page using Apple's PDFKit framework.
///
/// PDFKit is available on macOS but may not be available in all build environments
/// (e.g. Linux CI). When PDFKit is not available, this parser throws
/// ``LKCError/notImplemented(feature:)``.
///
/// ## Limitations
/// - Only extracts text content; images and annotations are ignored.
/// - Scanned PDFs with no embedded text layer will produce empty results.
///   For scanned documents, use ``VisionOCR`` from LKCML first.
public struct PDFParser: DocumentParser, Sendable {
    public let supportedTypes: [FileType] = [.pdf]

    public init() {}

    /// Parses a PDF file and extracts its text content.
    ///
    /// - Parameter url: The file URL of the PDF to parse.
    /// - Returns: A ``ParsedDocument`` containing the extracted text, title (derived from
    ///   filename), page count, and word count.
    /// - Throws: ``LKCError/parseError(filename:reason:)`` if the PDF cannot be opened.
    ///           ``LKCError/notImplemented(feature:)`` if PDFKit is not available.
    public func parse(url: URL) async throws -> ParsedDocument {
        #if canImport(PDFKit)
        guard let pdfDocument = PDFDocument(url: url) else {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Could not open PDF file. The file may be corrupted or password-protected."
            )
        }

        var textParts: [String] = []
        for i in 0..<pdfDocument.pageCount {
            if let page = pdfDocument.page(at: i) {
                if let pageText = page.string {
                    textParts.append(pageText)
                }
            }
        }

        let text = textParts.joined(separator: "\n")
        let wordCount = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        let title = url.deletingPathExtension().lastPathComponent

        return ParsedDocument(
            text: text,
            title: title,
            pageCount: pdfDocument.pageCount,
            wordCount: wordCount,
            metadata: [
                "parser": "PDFParser",
                "pageCount": String(pdfDocument.pageCount),
            ]
        )
        #else
        throw LKCError.notImplemented(feature: "PDF parsing (PDFKit not available)")
        #endif
    }
}
