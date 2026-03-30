import Foundation
import GRDB
import LKCCore

/// Repository for CRUD operations on the `documents` table, including FTS5 full-text search.
///
/// All methods accept a GRDB `Database` connection parameter so they can be
/// called inside `DatabaseActor.read` or `DatabaseActor.write` closures.
public struct DocumentRepository: Sendable {

    public init() {}

    // MARK: - Date Formatting

    private static let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func dateToString(_ date: Date) -> String {
        iso8601Formatter.string(from: date)
    }

    private static func stringToDate(_ string: String) -> Date {
        iso8601Formatter.date(from: string) ?? Date()
    }

    // MARK: - Row Mapping

    private static func documentFromRow(_ row: Row) -> Document {
        return Document(
            id: row["id"],
            courseId: row["course_id"],
            title: row["title"],
            filePath: row["file_path"],
            fileType: FileType(rawValue: row["file_type"]) ?? .txt,
            documentType: {
                if let raw: String = row["document_type"] {
                    return DocumentType(rawValue: raw)
                }
                return nil
            }(),
            contentHash: row["content_hash"],
            rawText: row["raw_text"],
            pageCount: row["page_count"],
            wordCount: row["word_count"],
            ingestedAt: stringToDate(row["ingested_at"]),
            updatedAt: stringToDate(row["updated_at"])
        )
    }

    // MARK: - CRUD

    /// Inserts a new document into the database.
    ///
    /// The FTS5 `documents_fts` table is populated automatically via triggers.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - document: The `Document` to insert.
    /// - Returns: The inserted `Document` (unchanged).
    /// - Throws: A `DatabaseError` if the insert fails.
    @discardableResult
    public func create(in db: Database, document: Document) throws -> Document {
        try db.execute(
            sql: """
                INSERT INTO documents
                    (id, course_id, title, file_path, file_type, document_type,
                     content_hash, raw_text, page_count, word_count, ingested_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                document.id,
                document.courseId,
                document.title,
                document.filePath,
                document.fileType.rawValue,
                document.documentType?.rawValue,
                document.contentHash,
                document.rawText,
                document.pageCount,
                document.wordCount,
                Self.dateToString(document.ingestedAt),
                Self.dateToString(document.updatedAt),
            ]
        )
        return document
    }

    /// Fetches a document by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The document ID to look up.
    /// - Returns: The matching `Document`, or `nil` if not found.
    public func get(in db: Database, id: String) throws -> Document? {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM documents WHERE id = ?",
            arguments: [id]
        )
        return rows.first.map(Self.documentFromRow)
    }

    /// Updates an existing document.
    ///
    /// The FTS5 `documents_fts` table is updated automatically via triggers.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - document: The `Document` with updated values.
    /// - Throws: A `DatabaseError` if the update fails.
    public func update(in db: Database, document: Document) throws {
        try db.execute(
            sql: """
                UPDATE documents SET
                    course_id = ?, title = ?, file_path = ?, file_type = ?,
                    document_type = ?, content_hash = ?, raw_text = ?,
                    page_count = ?, word_count = ?, updated_at = ?
                WHERE id = ?
                """,
            arguments: [
                document.courseId,
                document.title,
                document.filePath,
                document.fileType.rawValue,
                document.documentType?.rawValue,
                document.contentHash,
                document.rawText,
                document.pageCount,
                document.wordCount,
                Self.dateToString(document.updatedAt),
                document.id,
            ]
        )
    }

    /// Deletes a document by its primary key.
    ///
    /// The FTS5 `documents_fts` entry is removed automatically via triggers.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The document ID to delete.
    /// - Throws: A `DatabaseError` if the delete fails.
    public func delete(in db: Database, id: String) throws {
        try db.execute(
            sql: "DELETE FROM documents WHERE id = ?",
            arguments: [id]
        )
    }

    // MARK: - Queries

    /// Returns all documents ordered by most recently ingested first.
    public func listAll(in db: Database) throws -> [Document] {
        let rows = try Row.fetchAll(db, sql: "SELECT * FROM documents ORDER BY ingested_at DESC")
        return rows.map(Self.documentFromRow)
    }

    /// Finds all documents belonging to a given course.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - courseId: The course ID to filter by.
    /// - Returns: An array of matching `Document` values.
    public func findByCourse(in db: Database, courseId: String) throws -> [Document] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM documents WHERE course_id = ?",
            arguments: [courseId]
        )
        return rows.map(Self.documentFromRow)
    }

    /// Finds a document by its content hash.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - contentHash: The SHA-256 (or similar) hash to look up.
    /// - Returns: The matching `Document`, or `nil` if not found.
    public func findByHash(in db: Database, contentHash: String) throws -> Document? {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM documents WHERE content_hash = ?",
            arguments: [contentHash]
        )
        return rows.first.map(Self.documentFromRow)
    }

    /// Performs a full-text search on documents using the FTS5 `documents_fts` virtual table.
    ///
    /// The query string is passed directly to FTS5's MATCH operator. It supports
    /// standard FTS5 query syntax (e.g. `"contract" AND "breach"`, prefix queries
    /// like `neglig*`, etc.).
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - query: The FTS5 search query string.
    /// - Returns: An array of `Document` values matching the query, ordered by FTS5 rank.
    public func fullTextSearch(in db: Database, query: String) throws -> [Document] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT d.*
                FROM documents d
                JOIN documents_fts fts ON d.rowid = fts.rowid
                WHERE documents_fts MATCH ?
                ORDER BY rank
                """,
            arguments: [query]
        )
        return rows.map(Self.documentFromRow)
    }
}
