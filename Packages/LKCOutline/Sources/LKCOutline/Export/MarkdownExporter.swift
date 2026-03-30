import Foundation
import GRDB
import LKCCore
import LKCDB

/// Exports an outline as a Markdown document.
///
/// Sections are rendered as Markdown headings with depth corresponding to heading
/// level (`#` for depth 0, `##` for depth 1, etc.). Content is placed as plain
/// paragraphs beneath each heading. The exported file is written to the
/// `LegalKnowledgeCompiler/exports` directory inside Application Support.
public struct MarkdownExporter: Sendable {

    public init() {}

    /// Exports an outline to a Markdown file.
    ///
    /// - Parameters:
    ///   - outlineId: The ID of the outline to export.
    ///   - db: The database actor for reading outline sections.
    /// - Returns: A file URL pointing to the exported Markdown file.
    /// - Throws: A database error if sections cannot be read, or a file-system error
    ///   if the export directory cannot be created or the file cannot be written.
    public func export(outlineId: String, db: DatabaseActor) async throws -> URL {
        let sections = try await db.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT * FROM outline_sections
                    WHERE outline_id = ?
                    ORDER BY sort_order
                    """,
                arguments: [outlineId]
            )
        }

        var markdown = ""
        for row in sections {
            let depth: Int = row["depth"] ?? 0
            let title: String = row["title"] ?? ""
            let content: String? = row["content"]

            let heading = String(repeating: "#", count: depth + 1)
            markdown += "\(heading) \(title)\n\n"
            if let content = content, !content.isEmpty {
                markdown += "\(content)\n\n"
            }
        }

        let exportDir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("LegalKnowledgeCompiler/exports")
        try FileManager.default.createDirectory(
            at: exportDir,
            withIntermediateDirectories: true
        )
        let fileURL = exportDir.appendingPathComponent("outline-\(outlineId).md")
        try markdown.write(to: fileURL, atomically: true, encoding: .utf8)
        return fileURL
    }
}
