import Foundation
import SwiftUI
import LKCCore
import LKCDB
import LKCOutline

@Observable
public final class OutlineViewModel {
    private let outlineEngine: OutlineEngine?
    private let db: DatabaseActor

    public var courses: [Course] = []
    public var selectedCourseId: String?
    public var currentOutline: Outline?
    public var sections: [OutlineSection] = []
    public var selectedSection: OutlineSection?
    public var isGenerating: Bool = false
    public var progressMessage: String = ""

    public init(outlineEngine: OutlineEngine?, db: DatabaseActor) {
        self.outlineEngine = outlineEngine
        self.db = db
    }

    @MainActor
    public func loadCourses() async {
        do {
            courses = try await db.read { database in
                try CourseRepository().listAll(in: database)
            }
        } catch {
            print("[OutlineViewModel] Failed to load courses: \(error)")
        }
    }

    @MainActor
    public func generateOutline() async {
        guard let engine = outlineEngine,
              let courseId = selectedCourseId else { return }

        isGenerating = true
        progressMessage = "Starting..."

        do {
            let outline = try await engine.generateOutline(courseId: courseId) { [weak self] message in
                Task { @MainActor in
                    self?.progressMessage = message
                }
            }
            currentOutline = outline
            await loadSections(outlineId: outline.id)
        } catch {
            print("[OutlineViewModel] Generation failed: \(error)")
            progressMessage = "Failed: \(error.localizedDescription)"
        }

        isGenerating = false
    }

    @MainActor
    public func loadSections(outlineId: String) async {
        do {
            sections = try await db.read { database in
                let rows = try Row.fetchAll(database, sql: """
                    SELECT * FROM outline_sections
                    WHERE outline_id = ?
                    ORDER BY sort_order
                """, arguments: [outlineId])

                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

                return rows.compactMap { row -> OutlineSection? in
                    guard let id: String = row["id"],
                          let title: String = row["title"],
                          let sourceStr: String = row["content_source"],
                          let source = ContentSource(rawValue: sourceStr),
                          let updatedStr: String = row["updated_at"],
                          let updatedAt = formatter.date(from: updatedStr) else { return nil }

                    let sourceNodeIds: [String]? = (row["source_node_ids"] as String?).flatMap {
                        try? JSONDecoder().decode([String].self, from: Data($0.utf8))
                    }

                    return OutlineSection(
                        id: id,
                        outlineId: row["outline_id"] ?? outlineId,
                        parentId: row["parent_id"],
                        title: title,
                        content: row["content"],
                        contentSource: source,
                        sortOrder: row["sort_order"] ?? 0,
                        depth: row["depth"] ?? 0,
                        sourceNodeIds: sourceNodeIds,
                        gapFlag: (row["gap_flag"] as Int?) == 1,
                        updatedAt: updatedAt
                    )
                }
            }
        } catch {
            print("[OutlineViewModel] Failed to load sections: \(error)")
        }
    }

    @MainActor
    public func updateSection(id: String, content: String) async {
        guard let engine = outlineEngine else { return }
        do {
            try await engine.updateSection(sectionId: id, content: content)
            // Refresh
            if let outlineId = currentOutline?.id {
                await loadSections(outlineId: outlineId)
            }
        } catch {
            print("[OutlineViewModel] Failed to update section: \(error)")
        }
    }

    @MainActor
    public func regenerateSection(id: String) async {
        guard let engine = outlineEngine else { return }
        do {
            let _ = try await engine.regenerateSection(sectionId: id) { _ in }
        } catch {
            print("[OutlineViewModel] Failed to regenerate section: \(error)")
        }
    }

    @MainActor
    public func export(format: ExportFormat) async {
        guard let engine = outlineEngine,
              let outlineId = currentOutline?.id else { return }
        do {
            let url = try await engine.export(outlineId: outlineId, format: format)
            // Open in Finder
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            print("[OutlineViewModel] Export failed: \(error)")
        }
    }
}
