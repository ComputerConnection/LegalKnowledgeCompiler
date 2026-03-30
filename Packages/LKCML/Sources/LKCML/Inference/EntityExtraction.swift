import Foundation
import LKCCore

// MARK: - EntityExtractionService

/// Extracts legal entities from text using local ML inference.
///
/// The current stub implementation uses regex-based heuristics to detect common
/// legal entity patterns:
/// - **Case citations**: "Party v. Party" or "Party vs. Party"
/// - **Statute references**: Section symbols followed by numbers (e.g. "SS 1983")
/// - **Legal doctrines**: Phrases beginning with "doctrine of" or "rule of"
///
/// The real implementation will replace these heuristics with MLX model inference
/// for higher accuracy and broader entity coverage.
public struct EntityExtractionService: EntityExtractor, Sendable {

    // MARK: - Initialization

    public init() {}

    // MARK: - EntityExtractor Conformance

    /// Extracts legal entities from the provided text.
    ///
    /// - Parameter text: The text to analyze for legal entities.
    /// - Returns: An array of ``ExtractedEntity`` values found in the text.
    /// - Throws: ``LKCError/notImplemented(feature:)`` in the current stub.
    public func extract(from text: String) async throws -> [ExtractedEntity] {
        // Regex-based fallback until MLX inference is wired up.
        // Finds case citations, statute references, and legal doctrines.
        var entities: [ExtractedEntity] = []
        entities.append(contentsOf: Self.findCaseCitations(in: text))
        entities.append(contentsOf: Self.findStatuteReferences(in: text))
        entities.append(contentsOf: Self.findLegalDoctrines(in: text))
        entities.append(contentsOf: Self.findConstitutionalProvisions(in: text))

        // Deduplicate by canonical name
        var seen = Set<String>()
        entities = entities.filter { entity in
            let canonical = entity.text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if seen.contains(canonical) { return false }
            seen.insert(canonical)
            return true
        }

        return entities
    }

    // MARK: - Regex Helpers (for future fallback use)

    /// Finds case citation patterns like "Smith v. Jones" in the text.
    internal static func findCaseCitations(in text: String) -> [ExtractedEntity] {
        // Pattern: One or more capitalized words, then "v." or "vs.", then more words
        let pattern = #"([A-Z][a-zA-Z'.]+(?:\s+[A-Z][a-zA-Z'.]+)*)\s+v\.?\s*s?\.?\s+([A-Z][a-zA-Z'.]+(?:\s+[A-Z][a-zA-Z'.]+)*)"#
        return matches(for: pattern, in: text, entityType: .case_)
    }

    /// Finds statute references like "SS 1983" or "SS 42" in the text.
    internal static func findStatuteReferences(in text: String) -> [ExtractedEntity] {
        let pattern = #"\u{00A7}+\s*[\d]+(?:[.\-][\d]+)*"#
        return matches(for: pattern, in: text, entityType: .statute)
    }

    /// Finds legal doctrine patterns like "doctrine of X" or "rule of Y".
    internal static func findLegalDoctrines(in text: String) -> [ExtractedEntity] {
        let pattern = #"(?:doctrine|rule|principle|test|standard)\s+of\s+[a-zA-Z][a-zA-Z\s]{2,30}"#
        return matches(for: pattern, in: text, entityType: .concept)
    }

    /// Finds constitutional provisions like "First Amendment", "Due Process Clause", "14th Amendment".
    internal static func findConstitutionalProvisions(in text: String) -> [ExtractedEntity] {
        let amendments = #"(?:First|Second|Third|Fourth|Fifth|Sixth|Seventh|Eighth|Ninth|Tenth|Eleventh|Twelfth|Thirteenth|Fourteenth|Fifteenth|1st|2nd|3rd|4th|5th|6th|7th|8th|9th|10th|11th|12th|13th|14th|15th)\s+Amendment"#
        let clauses = #"(?:Due Process|Equal Protection|Commerce|Supremacy|Establishment|Free Exercise|Takings|Full Faith|Necessary and Proper)\s+Clause"#
        var results = matches(for: amendments, in: text, entityType: .statute)
        results.append(contentsOf: matches(for: clauses, in: text, entityType: .concept))
        return results
    }

    // MARK: - Private

    private static func matches(
        for pattern: String,
        in text: String,
        entityType: NodeType
    ) -> [ExtractedEntity] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }

        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let results = regex.matches(in: text, options: [], range: nsRange)

        return results.compactMap { result in
            guard let range = Range(result.range, in: text) else { return nil }
            let matched = String(text[range])
            let startOffset = text.distance(from: text.startIndex, to: range.lowerBound)
            let endOffset = text.distance(from: text.startIndex, to: range.upperBound)
            return ExtractedEntity(
                text: matched.trimmingCharacters(in: .whitespacesAndNewlines),
                entityType: entityType,
                confidence: 0.6,
                spanStart: startOffset,
                spanEnd: endOffset,
                metadata: ["source": "regex"]
            )
        }
    }
}
