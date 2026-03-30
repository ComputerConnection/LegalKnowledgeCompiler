import Foundation
import GRDB
import LKCCore

/// Repository for CRUD operations on the `courses` table.
///
/// All methods accept a GRDB `Database` connection parameter so they can be
/// called inside `DatabaseActor.read` or `DatabaseActor.write` closures.
public struct CourseRepository: Sendable {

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

    private static func courseFromRow(_ row: Row) -> Course {
        return Course(
            id: row["id"],
            name: row["name"],
            professor: row["professor"],
            semester: row["semester"],
            color: row["color"],
            createdAt: stringToDate(row["created_at"]),
            updatedAt: stringToDate(row["updated_at"])
        )
    }

    // MARK: - CRUD

    /// Inserts a new course into the database.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - course: The `Course` to insert.
    /// - Returns: The inserted `Course` (unchanged).
    /// - Throws: A `DatabaseError` if the insert fails.
    @discardableResult
    public func create(in db: Database, course: Course) throws -> Course {
        try db.execute(
            sql: """
                INSERT INTO courses (id, name, professor, semester, color, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                course.id,
                course.name,
                course.professor,
                course.semester,
                course.color,
                Self.dateToString(course.createdAt),
                Self.dateToString(course.updatedAt),
            ]
        )
        return course
    }

    /// Fetches a course by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The course ID to look up.
    /// - Returns: The matching `Course`, or `nil` if not found.
    public func get(in db: Database, id: String) throws -> Course? {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM courses WHERE id = ?",
            arguments: [id]
        )
        return rows.first.map(Self.courseFromRow)
    }

    /// Updates an existing course.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - course: The `Course` with updated values.
    /// - Throws: A `DatabaseError` if the update fails.
    public func update(in db: Database, course: Course) throws {
        try db.execute(
            sql: """
                UPDATE courses SET
                    name = ?, professor = ?, semester = ?, color = ?, updated_at = ?
                WHERE id = ?
                """,
            arguments: [
                course.name,
                course.professor,
                course.semester,
                course.color,
                Self.dateToString(course.updatedAt),
                course.id,
            ]
        )
    }

    /// Deletes a course by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The course ID to delete.
    /// - Throws: A `DatabaseError` if the delete fails.
    public func delete(in db: Database, id: String) throws {
        try db.execute(
            sql: "DELETE FROM courses WHERE id = ?",
            arguments: [id]
        )
    }

    /// Fetches all courses in the database.
    ///
    /// - Parameter db: An open database connection.
    /// - Returns: An array of all `Course` values, ordered by name.
    public func listAll(in db: Database) throws -> [Course] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM courses ORDER BY name"
        )
        return rows.map(Self.courseFromRow)
    }
}
