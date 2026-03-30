import Foundation
import LKCCore

/// Extracts and formats citation references from LLM-generated response text.
///
/// The Socratic prompt instructs the model to use `[N]` citation markers when
/// referencing source documents. `CitationFormatter` parses these markers,
/// links them to the retrieved ``SearchResult`` sources, and produces structured
/// ``Citation`` objects for display in the UI.
public struct CitationFormatter: Sendable {

    public init() {}

    /// Extracts `[N]` citation markers from response text and links them to sources.
    ///
    /// Scans the response text for all `[N]` patterns (where N is a 1-based integer),
    /// matches each index to the corresponding position in the `sources` array, and
    /// returns deduplicated ``Citation`` objects.
    ///
    /// - Parameters:
    ///   - text: The full response text from the cloud provider.
    ///   - sources: The array of ``SearchResult`` values that were included in the context.
    ///     Index 1 maps to `sources[0]`, index 2 maps to `sources[1]`, etc.
    /// - Returns: An array of ``Citation`` objects found in the text, deduplicated by index.
    public static func extractCitations(
        from text: String,
        sources: [SearchResult]
    ) -> [Citation] {
        var citations: [Citation] = []
        let pattern = "\\[(\\d+)\\]"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        let nsRange = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: nsRange)

        for match in matches {
            guard let range = Range(match.range(at: 1), in: text),
                  let index = Int(text[range]),
                  index > 0,
                  index <= sources.count
            else {
                continue
            }

            let source = sources[index - 1]
            let citation = Citation(
                index: index,
                documentId: source.documentId ?? source.id,
                documentTitle: source.title,
                excerpt: source.excerpt,
                pageNumber: nil
            )
            if !citations.contains(where: { $0.index == index }) {
                citations.append(citation)
            }
        }
        return citations
    }

    /// Formats an array of citations as a footnote block suitable for display.
    ///
    /// Each citation is rendered on its own line in the format:
    /// `[1] Document Title: "excerpt text"`
    ///
    /// - Parameter citations: The citations to format.
    /// - Returns: A newline-separated string of formatted footnotes.
    public static func formatFootnotes(citations: [Citation]) -> String {
        citations.map { citation in
            "[\(citation.index)] \(citation.documentTitle): \"\(citation.excerpt)\""
        }.joined(separator: "\n")
    }
}
