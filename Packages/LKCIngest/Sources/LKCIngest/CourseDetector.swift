import Foundation
import LKCCore

// MARK: - CourseDetector

/// Detects courses from a collection of documents by analyzing folder structure,
/// filename patterns, and content keywords.
///
/// The course detector uses a heuristic approach to group documents:
/// 1. **Folder grouping** -- documents in the same parent folder are likely from the same course.
/// 2. **Filename patterns** -- common prefixes or course-code patterns (e.g. "CON LAW",
///    "TORTS", "CIV PRO") are used to cluster documents.
/// 3. **Content analysis** -- keyword frequency in document text is analyzed to identify
///    subject-matter clusters.
///
/// The current implementation focuses on folder-based grouping. A future version
/// will integrate MLX course classification for content-based detection.
public struct CourseDetector: Sendable {

    public init() {}

    /// Detects probable courses from a set of documents.
    ///
    /// - Parameter documents: The documents to analyze.
    /// - Returns: An array of ``DetectedCourse`` values with suggested groupings.
    ///   Each detected course includes the documents that likely belong to it and
    ///   a confidence score.
    public func detect(documents: [Document]) async throws -> [DetectedCourse] {
        var detectedCourses: [DetectedCourse] = []

        // Strategy 1: Group by parent folder
        let folderGroups = groupByFolder(documents: documents)
        for (folderName, docIds) in folderGroups {
            if docIds.count >= 2 {
                detectedCourses.append(DetectedCourse(
                    name: folderName,
                    documentIds: docIds,
                    confidence: 0.7
                ))
            }
        }

        // Strategy 2: Group by filename prefix patterns
        let prefixGroups = groupByFilenamePrefix(documents: documents)
        for (prefix, docIds) in prefixGroups {
            // Only add if not already covered by folder grouping
            let alreadyCovered = detectedCourses.contains { existing in
                let overlap = Set(existing.documentIds).intersection(Set(docIds))
                return Double(overlap.count) / Double(docIds.count) > 0.5
            }
            if !alreadyCovered && docIds.count >= 2 {
                detectedCourses.append(DetectedCourse(
                    name: prefix,
                    documentIds: docIds,
                    confidence: 0.5
                ))
            }
        }

        // Strategy 3: Match common law course name patterns in text
        let patternGroups = try groupByContentPatterns(documents: documents)
        for (courseName, docIds) in patternGroups {
            let alreadyCovered = detectedCourses.contains { existing in
                existing.name.lowercased() == courseName.lowercased()
            }
            if !alreadyCovered && docIds.count >= 2 {
                detectedCourses.append(DetectedCourse(
                    name: courseName,
                    documentIds: docIds,
                    confidence: 0.6
                ))
            }
        }

        return detectedCourses.sorted { $0.confidence > $1.confidence }
    }

    // MARK: - Private Helpers

    /// Groups documents by their parent folder name.
    private func groupByFolder(documents: [Document]) -> [String: [String]] {
        var groups: [String: [String]] = [:]
        for doc in documents {
            let url = URL(fileURLWithPath: doc.filePath)
            let folderName = url.deletingLastPathComponent().lastPathComponent
            if !folderName.isEmpty && folderName != "/" && folderName != "." {
                groups[folderName, default: []].append(doc.id)
            }
        }
        return groups
    }

    /// Groups documents by common filename prefixes.
    ///
    /// Extracts the first significant word(s) from each filename and groups
    /// documents that share the same prefix.
    private func groupByFilenamePrefix(documents: [Document]) -> [String: [String]] {
        var groups: [String: [String]] = [:]
        for doc in documents {
            let url = URL(fileURLWithPath: doc.filePath)
            let filename = url.deletingPathExtension().lastPathComponent
            let prefix = extractPrefix(from: filename)
            if !prefix.isEmpty {
                groups[prefix, default: []].append(doc.id)
            }
        }
        return groups
    }

    /// Extracts a course-like prefix from a filename.
    ///
    /// Examples:
    /// - "ConLaw - Week 3 Notes" -> "ConLaw"
    /// - "Torts_CaseBrief_Palsgraf" -> "Torts"
    /// - "CIV PRO Outline" -> "CIV PRO"
    private func extractPrefix(from filename: String) -> String {
        // Split on common delimiters
        let delimiters = CharacterSet(charactersIn: "-_. ")
        let parts = filename.components(separatedBy: delimiters).filter { !$0.isEmpty }

        guard let first = parts.first else { return "" }

        // If the first part looks like a course code (all caps, or common abbreviation),
        // check if the second part is also part of the course name
        if parts.count >= 2 {
            let second = parts[1]
            let combined = "\(first) \(second)"

            // Common two-word course patterns
            let twoWordPatterns = [
                "CIV PRO", "CON LAW", "CRIM LAW", "CRIM PRO",
                "LEGAL WRITING", "LEGAL RESEARCH", "PROF RESP",
            ]
            if twoWordPatterns.contains(combined.uppercased()) {
                return combined
            }
        }

        return first
    }

    /// Matches common law course name patterns in document text content.
    private func groupByContentPatterns(documents: [Document]) throws -> [String: [String]] {
        let coursePatterns: [String: [String]] = [
            "Torts": ["negligence", "duty of care", "proximate cause", "strict liability", "intentional tort"],
            "Contracts": ["consideration", "offer and acceptance", "breach of contract", "promissory estoppel", "UCC"],
            "Constitutional Law": ["due process", "equal protection", "first amendment", "commerce clause", "judicial review"],
            "Criminal Law": ["mens rea", "actus reus", "homicide", "felony", "misdemeanor"],
            "Civil Procedure": ["personal jurisdiction", "subject matter jurisdiction", "discovery", "pleading", "summary judgment"],
            "Property": ["adverse possession", "easement", "fee simple", "tenancy", "landlord"],
            "Evidence": ["hearsay", "relevance", "privilege", "authentication", "best evidence"],
        ]

        var groups: [String: [String]] = [:]

        for doc in documents {
            guard let text = doc.rawText?.lowercased() else { continue }

            for (courseName, keywords) in coursePatterns {
                let matchCount = keywords.filter { text.contains($0) }.count
                // Require at least 2 keyword matches to suggest a course
                if matchCount >= 2 {
                    groups[courseName, default: []].append(doc.id)
                }
            }
        }

        return groups
    }
}
