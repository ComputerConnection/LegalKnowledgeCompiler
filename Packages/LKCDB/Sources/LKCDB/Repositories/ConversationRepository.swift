import Foundation
import GRDB
import LKCCore

/// Repository for CRUD operations on the `conversations` and `messages` tables.
///
/// All methods accept a GRDB `Database` connection parameter so they can be
/// called inside `DatabaseActor.read` or `DatabaseActor.write` closures.
public struct ConversationRepository: Sendable {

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

    private static func conversationFromRow(_ row: Row) -> Conversation {
        return Conversation(
            id: row["id"],
            title: row["title"],
            courseId: row["course_id"],
            topicNodeId: row["topic_node_id"],
            createdAt: stringToDate(row["created_at"]),
            updatedAt: stringToDate(row["updated_at"])
        )
    }

    private static func messageFromRow(_ row: Row) -> Message {
        let citationsString: String? = row["citations"]
        var citations: [Citation]?
        if let citationsString,
           let data = citationsString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([Citation].self, from: data) {
            citations = decoded
        }

        return Message(
            id: row["id"],
            conversationId: row["conversation_id"],
            role: MessageRole(rawValue: row["role"]) ?? .user,
            content: row["content"],
            citations: citations,
            tokenCount: row["token_count"],
            createdAt: stringToDate(row["created_at"]),
            sequence: row["sequence"]
        )
    }

    private static func citationsToString(_ citations: [Citation]?) -> String? {
        guard let citations else { return nil }
        guard let data = try? JSONEncoder().encode(citations) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Conversation CRUD

    /// Inserts a new conversation into the database.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - conversation: The `Conversation` to insert.
    /// - Returns: The inserted `Conversation` (unchanged).
    /// - Throws: A `DatabaseError` if the insert fails.
    @discardableResult
    public func createConversation(in db: Database, conversation: Conversation) throws -> Conversation {
        try db.execute(
            sql: """
                INSERT INTO conversations (id, title, course_id, topic_node_id, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                conversation.id,
                conversation.title,
                conversation.courseId,
                conversation.topicNodeId,
                Self.dateToString(conversation.createdAt),
                Self.dateToString(conversation.updatedAt),
            ]
        )
        return conversation
    }

    /// Fetches a conversation by its primary key.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The conversation ID to look up.
    /// - Returns: The matching `Conversation`, or `nil` if not found.
    public func getConversation(in db: Database, id: String) throws -> Conversation? {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM conversations WHERE id = ?",
            arguments: [id]
        )
        return rows.first.map(Self.conversationFromRow)
    }

    /// Lists all conversations for a given course, ordered by most recently updated first.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - courseId: The course ID to filter by. Pass `nil` to list conversations with no course.
    /// - Returns: An array of matching `Conversation` values.
    public func listConversations(in db: Database, courseId: String?) throws -> [Conversation] {
        let rows: [Row]
        if let courseId {
            rows = try Row.fetchAll(
                db,
                sql: "SELECT * FROM conversations WHERE course_id = ? ORDER BY updated_at DESC",
                arguments: [courseId]
            )
        } else {
            rows = try Row.fetchAll(
                db,
                sql: "SELECT * FROM conversations ORDER BY updated_at DESC"
            )
        }
        return rows.map(Self.conversationFromRow)
    }

    /// Updates a conversation's title and updated_at timestamp.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The conversation ID to update.
    ///   - title: The new title.
    public func updateTitle(in db: Database, id: String, title: String) throws {
        try db.execute(
            sql: "UPDATE conversations SET title = ?, updated_at = ? WHERE id = ?",
            arguments: [title, Self.dateToString(Date()), id]
        )
    }

    /// Deletes a conversation and all its messages (via CASCADE).
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - id: The conversation ID to delete.
    /// - Throws: A `DatabaseError` if the delete fails.
    public func deleteConversation(in db: Database, id: String) throws {
        try db.execute(
            sql: "DELETE FROM conversations WHERE id = ?",
            arguments: [id]
        )
    }

    // MARK: - Message CRUD

    /// Inserts a new message into the database.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - message: The `Message` to insert.
    /// - Returns: The inserted `Message` (unchanged).
    /// - Throws: A `DatabaseError` if the insert fails.
    @discardableResult
    public func addMessage(in db: Database, message: Message) throws -> Message {
        try db.execute(
            sql: """
                INSERT INTO messages
                    (id, conversation_id, role, content, citations, token_count, created_at, sequence)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                message.id,
                message.conversationId,
                message.role.rawValue,
                message.content,
                Self.citationsToString(message.citations),
                message.tokenCount,
                Self.dateToString(message.createdAt),
                message.sequence,
            ]
        )
        return message
    }

    /// Fetches all messages in a conversation, ordered by sequence number.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - conversationId: The conversation ID to fetch messages for.
    /// - Returns: An array of `Message` values in sequence order.
    public func getMessages(in db: Database, conversationId: String) throws -> [Message] {
        let rows = try Row.fetchAll(
            db,
            sql: "SELECT * FROM messages WHERE conversation_id = ? ORDER BY sequence ASC",
            arguments: [conversationId]
        )
        return rows.map(Self.messageFromRow)
    }
}
