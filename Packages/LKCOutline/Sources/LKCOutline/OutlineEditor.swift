import Foundation
import LKCCore
import LKCDB

/// Provides section-level editing operations for outlines with manual edit preservation.
///
/// `OutlineEditor` supports updating section content (marking it as manually edited),
/// moving sections within the hierarchy, and deleting sections. Manual edits are
/// preserved across outline regeneration by tracking the ``ContentSource``.
public struct OutlineEditor: Sendable {
    private let db: DatabaseActor

    /// Creates a new outline editor.
    ///
    /// - Parameter db: The database actor for persistence.
    public init(db: DatabaseActor) {
        self.db = db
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

    // MARK: - Operations

    /// Updates a section's content and marks it as manually edited.
    ///
    /// The ``ContentSource`` is set to `.manual` so that future outline regeneration
    /// can detect and preserve the student's edits.
    ///
    /// - Parameters:
    ///   - id: The section ID to update.
    ///   - content: The new content text.
    public func updateSection(id: String, content: String) async throws {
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
                    id,
                ]
            )
        }
    }

    /// Moves a section to a new position in the outline hierarchy.
    ///
    /// - Parameters:
    ///   - id: The section ID to move.
    ///   - newParentId: The new parent section ID, or `nil` to make it a top-level section.
    ///   - newSortOrder: The new sort order within the parent's children.
    public func moveSection(
        id: String,
        newParentId: String?,
        newSortOrder: Int
    ) async throws {
        let newDepth = newParentId != nil ? 1 : 0
        try await db.write { db in
            try db.execute(
                sql: """
                    UPDATE outline_sections
                    SET parent_id = ?, sort_order = ?, depth = ?, updated_at = ?
                    WHERE id = ?
                    """,
                arguments: [
                    newParentId,
                    newSortOrder,
                    newDepth,
                    Self.dateToString(Date()),
                    id,
                ]
            )
        }
    }

    /// Deletes a section from the outline.
    ///
    /// Child sections are not automatically deleted; callers should handle
    /// reparenting or cascading deletion as needed.
    ///
    /// - Parameter id: The section ID to delete.
    public func deleteSection(id: String) async throws {
        try await db.write { db in
            try db.execute(
                sql: "DELETE FROM outline_sections WHERE id = ?",
                arguments: [id]
            )
        }
    }
}
