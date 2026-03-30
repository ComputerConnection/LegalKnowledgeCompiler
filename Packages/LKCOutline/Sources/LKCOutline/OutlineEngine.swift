import Foundation
import LKCCore
import LKCDB
import LKCNet
import LKCGraph

/// The main orchestrator for outline generation and management.
///
/// `OutlineEngine` coordinates the full outline lifecycle: loading a course subgraph,
/// building a hierarchical outline structure from graph topology, persisting outline
/// sections to the database, detecting coverage gaps, and exporting to various formats.
public final class OutlineEngine: Sendable {
    private let db: DatabaseActor
    private let cloudProvider: any CloudProvider
    private let graphEngine: GraphEngine

    /// Creates a new outline engine.
    ///
    /// - Parameters:
    ///   - db: The database actor for persistence.
    ///   - cloudProvider: The cloud LLM provider for content synthesis.
    ///   - graphEngine: The graph engine for subgraph retrieval.
    public init(
        db: DatabaseActor,
        cloudProvider: any CloudProvider,
        graphEngine: GraphEngine
    ) {
        self.db = db
        self.cloudProvider = cloudProvider
        self.graphEngine = graphEngine
    }

    // MARK: - Date Formatting

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func dateToString(_ date: Date) -> String {
        iso8601Formatter.string(from: date)
    }

    // MARK: - Generation

    /// Generates a complete outline for a course from its knowledge graph.
    ///
    /// The generation process:
    /// 1. Loads the course subgraph via ``GraphEngine/courseSubgraph(courseId:)``.
    /// 2. Builds a hierarchical section structure using ``OutlineBuilder``.
    /// 3. Persists the outline and all sections to the database.
    /// 4. Detects thin-coverage sections using ``GapDetector``.
    ///
    /// - Parameters:
    ///   - courseId: The course to generate an outline for.
    ///   - onProgress: A callback invoked with progress descriptions as each stage completes.
    /// - Returns: The generated ``Outline`` record.
    /// - Throws: ``LKCError`` if the course graph cannot be loaded or the database write fails.
    public func generateOutline(
        courseId: String,
        onProgress: @escaping @Sendable (String) -> Void
    ) async throws -> Outline {
        onProgress("Loading course graph...")
        let subgraph = try await graphEngine.courseSubgraph(courseId: courseId)

        onProgress("Building outline structure...")
        let builder = OutlineBuilder()
        let sections = builder.buildHierarchy(from: subgraph)

        let outline = Outline(
            id: UUID().uuidString,
            courseId: courseId,
            version: 1,
            generatedAt: Date(),
            isCurrent: true
        )

        // Store outline record
        try await db.write { db in
            try db.execute(
                sql: """
                    INSERT INTO outlines (id, course_id, version, generated_at, is_current)
                    VALUES (?, ?, ?, ?, ?)
                    """,
                arguments: [
                    outline.id,
                    outline.courseId,
                    outline.version,
                    Self.dateToString(outline.generatedAt),
                    outline.isCurrent ? 1 : 0,
                ]
            )
        }

        // Persist each section with its outline ID
        for (index, section) in sections.enumerated() {
            onProgress("Storing section \(index + 1)/\(sections.count): \(section.title)...")

            let storedSection = OutlineSection(
                id: section.id,
                outlineId: outline.id,
                parentId: section.parentId,
                title: section.title,
                content: section.content,
                contentSource: section.contentSource,
                sortOrder: index,
                depth: section.depth,
                sourceNodeIds: section.sourceNodeIds,
                gapFlag: section.gapFlag,
                updatedAt: Date()
            )

            let sourceNodeIdsJSON: String? = {
                guard let ids = storedSection.sourceNodeIds else { return nil }
                guard let data = try? JSONEncoder().encode(ids) else { return nil }
                return String(data: data, encoding: .utf8)
            }()

            try await db.write { db in
                try db.execute(
                    sql: """
                        INSERT INTO outline_sections
                            (id, outline_id, parent_id, title, content, content_source,
                             sort_order, depth, source_node_ids, gap_flag, updated_at)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                    arguments: [
                        storedSection.id,
                        storedSection.outlineId,
                        storedSection.parentId,
                        storedSection.title,
                        storedSection.content,
                        storedSection.contentSource.rawValue,
                        storedSection.sortOrder,
                        storedSection.depth,
                        sourceNodeIdsJSON,
                        storedSection.gapFlag ? 1 : 0,
                        Self.dateToString(storedSection.updatedAt),
                    ]
                )
            }
        }

        // Detect coverage gaps
        let gapDetector = GapDetector()
        let gaps = gapDetector.detectGaps(sections: sections, subgraph: subgraph)
        onProgress("Found \(gaps.count) thin coverage sections")

        return outline
    }

    // MARK: - Section Operations

    /// Regenerates a single section's content using the cloud provider.
    ///
    /// - Parameters:
    ///   - sectionId: The ID of the section to regenerate.
    ///   - onToken: A callback invoked with each streamed text chunk.
    /// - Returns: The updated ``OutlineSection``.
    /// - Throws: ``LKCError/notImplemented(feature:)`` (currently a stub).
    public func regenerateSection(
        sectionId: String,
        onToken: @escaping @Sendable (String) -> Void
    ) async throws -> OutlineSection {
        throw LKCError.notImplemented(feature: "Section regeneration")
    }

    /// Updates the content of a section, marking it as manually edited.
    ///
    /// - Parameters:
    ///   - sectionId: The ID of the section to update.
    ///   - content: The new content text.
    public func updateSection(sectionId: String, content: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE outline_sections
                    SET content = ?, content_source = 'manual', updated_at = ?
                    WHERE id = ?
                    """,
                arguments: [
                    content,
                    Self.dateToString(Date()),
                    sectionId,
                ]
            )
        }
    }

    // MARK: - Export

    /// Exports an outline in the specified format.
    ///
    /// - Parameters:
    ///   - outlineId: The ID of the outline to export.
    ///   - format: The desired export format.
    /// - Returns: A file URL pointing to the exported file.
    /// - Throws: ``LKCError/notImplemented(feature:)`` for formats not yet implemented.
    public func export(outlineId: String, format: ExportFormat) async throws -> URL {
        switch format {
        case .markdown:
            return try await MarkdownExporter().export(outlineId: outlineId, db: db)
        case .docx:
            return try await DocxExporter().export(outlineId: outlineId, db: db)
        case .pdf:
            return try await PDFExporter().export(outlineId: outlineId, db: db)
        case .jsonGraph:
            return try await JSONGraphExporter().export(outlineId: outlineId, db: db)
        }
    }

    /// Exports the knowledge graph (or a course subgraph) as JSON.
    ///
    /// - Parameter courseId: A course ID to export a subgraph for, or `nil` for the full graph.
    /// - Returns: A file URL pointing to the exported JSON file.
    public func exportGraph(courseId: String?) async throws -> URL {
        try await JSONGraphExporter().exportGraph(
            courseId: courseId,
            db: db,
            graphEngine: graphEngine
        )
    }
}

// MARK: - ExportFormat

/// The available export formats for outlines.
public enum ExportFormat: Sendable {
    /// Microsoft Word document format.
    case docx
    /// Portable Document Format.
    case pdf
    /// Markdown plain text format.
    case markdown
    /// JSON representation of the knowledge graph.
    case jsonGraph
}
