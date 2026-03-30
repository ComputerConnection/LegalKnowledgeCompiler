import Foundation
import LKCCore
import LKCDB

/// Manages conversation lifecycle and message history persistence.
///
/// `ConversationManager` provides a high-level API over the ``ConversationRepository``
/// for creating, retrieving, and listing conversations and their messages. It wraps
/// all database access through ``DatabaseActor`` for safe concurrent access.
public struct ConversationManager: Sendable {
    private let db: DatabaseActor

    /// Creates a new conversation manager.
    ///
    /// - Parameter db: The database actor for persistence operations.
    public init(db: DatabaseActor) {
        self.db = db
    }

    /// Retrieves an existing conversation or creates a new one.
    ///
    /// If a conversation with the given `id` already exists in the database, it is
    /// returned as-is. Otherwise, a new conversation is created with the specified
    /// course and topic associations.
    ///
    /// - Parameters:
    ///   - id: The conversation ID to look up or use for the new conversation.
    ///   - courseId: An optional course ID to associate with a new conversation.
    ///   - topicNodeId: An optional topic node ID to associate with a new conversation.
    /// - Returns: The existing or newly created ``Conversation``.
    public func getOrCreate(
        id: String,
        courseId: String?,
        topicNodeId: String?
    ) async throws -> Conversation {
        if let existing = try await db.read({ db in
            try ConversationRepository().getConversation(in: db, id: id)
        }) {
            return existing
        }
        let conversation = Conversation(
            id: id,
            title: nil,
            courseId: courseId,
            topicNodeId: topicNodeId,
            createdAt: Date(),
            updatedAt: Date()
        )
        return try await db.write { db in
            try ConversationRepository().createConversation(in: db, conversation: conversation)
        }
    }

    /// Retrieves the most recent messages in a conversation.
    ///
    /// Messages are fetched in sequence order and then trimmed to the last
    /// `maxMessages` entries to keep conversation context within token limits.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation to fetch messages for.
    ///   - maxMessages: The maximum number of recent messages to return.
    /// - Returns: An array of ``Message`` values, ordered by sequence number.
    public func getHistory(
        conversationId: String,
        maxMessages: Int
    ) async throws -> [Message] {
        let allMessages = try await db.read { db in
            try ConversationRepository().getMessages(in: db, conversationId: conversationId)
        }
        return Array(allMessages.suffix(maxMessages))
    }

    /// Persists a message to the database.
    ///
    /// - Parameter message: The ``Message`` to insert.
    public func addMessage(_ message: Message) async throws {
        try await db.write { db in
            try ConversationRepository().addMessage(in: db, message: message)
        }
    }

    /// Updates a conversation's title.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation to update.
    ///   - title: The new title string.
    public func updateTitle(conversationId: String, title: String) async throws {
        try await db.write { db in
            try ConversationRepository().updateTitle(in: db, id: conversationId, title: title)
        }
    }

    /// Lists conversations, optionally filtered by course.
    ///
    /// - Parameter courseId: A course ID to filter by, or `nil` for all conversations.
    /// - Returns: An array of ``Conversation`` values ordered by most recently updated first.
    public func list(courseId: String?) async throws -> [Conversation] {
        try await db.read { db in
            try ConversationRepository().listConversations(in: db, courseId: courseId)
        }
    }
}
