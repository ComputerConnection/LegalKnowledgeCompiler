import Foundation
import LKCCore
import Markdown

// MARK: - MarkdownParser

/// Parses Markdown (`.md`) files using Apple's swift-markdown library.
///
/// The parser reads the file content, parses it into a Markdown AST using
/// `Document(parsing:)`, then extracts the plain text by walking the tree.
/// This approach correctly handles:
/// - Headings, paragraphs, and block quotes
/// - Inline formatting (bold, italic, code spans)
/// - Lists (ordered and unordered)
/// - Code blocks
/// - Links and images (text is extracted, URLs are discarded)
///
/// ## Title Extraction
/// If the document begins with a level-1 heading (`# Title`), that heading's text
/// is used as the document title. Otherwise, the filename is used.
public struct MarkdownParser: DocumentParser, Sendable {
    public let supportedTypes: [FileType] = [.md]

    public init() {}

    /// Parses a Markdown file and extracts its text content.
    ///
    /// - Parameter url: The file URL of the Markdown file to parse.
    /// - Returns: A ``ParsedDocument`` containing the extracted text, title (from the
    ///   first `#` heading or filename), and word count.
    /// - Throws: ``LKCError/parseError(filename:reason:)`` if the file cannot be read.
    public func parse(url: URL) async throws -> ParsedDocument {
        let rawContent: String
        do {
            rawContent = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw LKCError.parseError(
                filename: url.lastPathComponent,
                reason: "Could not read Markdown file: \(error.localizedDescription)"
            )
        }

        let markdownDoc = Markdown.Document(parsing: rawContent)

        // Extract plain text by walking the AST
        var textExtractor = MarkdownTextExtractor()
        textExtractor.visit(markdownDoc)
        let text = textExtractor.result

        // Try to extract title from first H1 heading
        var titleExtractor = MarkdownTitleExtractor()
        titleExtractor.visit(markdownDoc)
        let title = titleExtractor.title ?? url.deletingPathExtension().lastPathComponent

        let wordCount = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count

        return ParsedDocument(
            text: text,
            title: title,
            pageCount: nil,
            wordCount: wordCount,
            metadata: [
                "parser": "MarkdownParser",
            ]
        )
    }
}

// MARK: - MarkdownTextExtractor

/// A Markdown walker that collects all text content from a parsed AST.
private struct MarkdownTextExtractor: MarkupWalker {
    var result: String = ""

    mutating func visitText(_ text: Markdown.Text) {
        result += text.string
    }

    mutating func visitSoftBreak(_ softBreak: SoftBreak) {
        result += " "
    }

    mutating func visitLineBreak(_ lineBreak: LineBreak) {
        result += "\n"
    }

    mutating func visitParagraph(_ paragraph: Paragraph) {
        descendInto(paragraph)
        result += "\n\n"
    }

    mutating func visitHeading(_ heading: Heading) {
        descendInto(heading)
        result += "\n\n"
    }

    mutating func visitListItem(_ listItem: ListItem) {
        result += "- "
        descendInto(listItem)
        result += "\n"
    }

    mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
        result += codeBlock.code
        result += "\n\n"
    }

    mutating func visitInlineCode(_ inlineCode: InlineCode) {
        result += inlineCode.code
    }

    mutating func visitBlockQuote(_ blockQuote: BlockQuote) {
        descendInto(blockQuote)
        result += "\n"
    }

    mutating func visitThematicBreak(_ thematicBreak: ThematicBreak) {
        result += "\n---\n"
    }
}

// MARK: - MarkdownTitleExtractor

/// A Markdown walker that extracts the text of the first level-1 heading.
private struct MarkdownTitleExtractor: MarkupWalker {
    var title: String?
    private var isCollecting = false
    private var collectedText = ""

    mutating func visitHeading(_ heading: Heading) {
        if title == nil && heading.level == 1 {
            isCollecting = true
            descendInto(heading)
            isCollecting = false
            title = collectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    mutating func visitText(_ text: Markdown.Text) {
        if isCollecting {
            collectedText += text.string
        }
    }
}
