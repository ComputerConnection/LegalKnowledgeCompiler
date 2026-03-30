import Foundation
import LKCCore
import LKCDB
import LKCNet
import LKCGraph

/// The main orchestrator for Socratic dialogue in the Legal Knowledge Compiler.
///
/// `SocraticEngine` coordinates the full lifecycle of a Socratic conversation turn:
/// retrieving relevant context via the RAG pipeline, streaming a response from the
/// cloud provider, extracting citations, enforcing academic-integrity guardrails,
/// and persisting the conversation history.
public final class SocraticEngine: Sendable {
    private let db: DatabaseActor
    private let cloudProvider: any CloudProvider
    private let graphEngine: GraphEngine
    private let ragPipeline: RAGPipeline
    private let conversationManager: ConversationManager

    /// Creates a new Socratic engine.
    ///
    /// - Parameters:
    ///   - db: The database actor for persistence.
    ///   - cloudProvider: The cloud LLM provider used for generating responses.
    ///   - graphEngine: The graph engine for knowledge-graph operations.
    ///   - embeddingProvider: The embedding provider used by the RAG pipeline.
    public init(
        db: DatabaseActor,
        cloudProvider: any CloudProvider,
        graphEngine: GraphEngine,
        embeddingProvider: any EmbeddingProvider
    ) {
        self.db = db
        self.cloudProvider = cloudProvider
        self.graphEngine = graphEngine
        self.ragPipeline = RAGPipeline(
            graphEngine: graphEngine,
            embeddingProvider: embeddingProvider,
            db: db
        )
        self.conversationManager = ConversationManager(db: db)
    }

    /// Starts or continues a Socratic conversation by processing a student question.
    ///
    /// This method performs the following steps:
    /// 1. Gets or creates a conversation record.
    /// 2. Retrieves relevant context via the RAG pipeline.
    /// 3. Builds a context string from retrieved sources.
    /// 4. Loads conversation history from the database.
    /// 5. Constructs messages for the cloud provider.
    /// 6. Validates input against academic-integrity guardrails.
    /// 7. Streams the response from the cloud provider, calling `onToken` for each chunk.
    /// 8. Extracts citations from the response text.
    /// 9. Validates the output against guardrails.
    /// 10. Persists both the user and assistant messages.
    ///
    /// - Parameters:
    ///   - question: The student's question or response text.
    ///   - conversationId: An existing conversation ID to continue, or `nil` to start a new one.
    ///   - scope: An optional scope limiting the RAG retrieval to a specific course or topic.
    ///   - onToken: A callback invoked with each streamed text chunk as it arrives.
    /// - Returns: A ``SocraticResponse`` containing the full assistant message, citations,
    ///   conversation ID, and retrieved sources.
    /// - Throws: ``LKCError`` if guardrails are violated, the provider fails, or a database
    ///   error occurs.
    public func ask(
        question: String,
        conversationId: String?,
        scope: ConversationScope?,
        onToken: @escaping @Sendable (String) -> Void
    ) async throws -> SocraticResponse {
        // 1. Check guardrails on input (before expensive operations)
        try GuardrailChecker.validateInput(question: question)

        // 2. Get or create conversation
        let convId = conversationId ?? UUID().uuidString
        let _ = try await conversationManager.getOrCreate(
            id: convId,
            courseId: scope?.courseId,
            topicNodeId: scope?.topicNodeId
        )

        // 3. Retrieve relevant context via RAG pipeline
        let retrievedSources = try await ragPipeline.retrieve(
            query: question,
            scope: scope,
            topK: 5
        )

        // 4. Build context string from retrieved sources
        let contextString = retrievedSources.map { result in
            "[\(result.title)] (Source ID: \(result.id))\n\(result.excerpt)"
        }.joined(separator: "\n\n---\n\n")

        // 5. Get conversation history
        let history = try await conversationManager.getHistory(
            conversationId: convId,
            maxMessages: 10
        )

        // 6. Build messages for the cloud provider
        let (systemPrompt, messages) = SocraticPrompt.buildMessages(
            context: contextString,
            conversationHistory: history.map { msg in
                ProviderMessage(role: msg.role, content: msg.content)
            },
            userQuestion: question
        )

        // 7. Stream response from cloud provider
        var fullResponse = ""
        let stream = cloudProvider.stream(
            systemPrompt: systemPrompt,
            messages: messages,
            maxTokens: 2048,
            temperature: 0.7
        )

        for try await chunk in stream {
            fullResponse += chunk.text
            onToken(chunk.text)
        }

        // 8. Extract citations
        let citations = CitationFormatter.extractCitations(
            from: fullResponse,
            sources: retrievedSources
        )

        // 9. Check guardrails on output
        try GuardrailChecker.validateOutput(response: fullResponse)

        // 10. Store messages
        let userMessage = Message(
            id: UUID().uuidString,
            conversationId: convId,
            role: .user,
            content: question,
            citations: nil,
            tokenCount: nil,
            createdAt: Date(),
            sequence: (history.last?.sequence ?? -1) + 1
        )
        let assistantMessage = Message(
            id: UUID().uuidString,
            conversationId: convId,
            role: .assistant,
            content: fullResponse,
            citations: citations,
            tokenCount: nil,
            createdAt: Date(),
            sequence: (history.last?.sequence ?? -1) + 2
        )

        try await conversationManager.addMessage(userMessage)
        try await conversationManager.addMessage(assistantMessage)

        // Auto-title the conversation with the first question
        if history.isEmpty {
            let title = String(question.prefix(60)) + (question.count > 60 ? "..." : "")
            try? await conversationManager.updateTitle(conversationId: convId, title: title)
        }

        return SocraticResponse(
            message: assistantMessage,
            citations: citations,
            conversationId: convId,
            retrievedSources: retrievedSources
        )
    }

    /// Pins a dialogue exchange to the knowledge graph as an insight node.
    ///
    /// Creates a ``NodeType/note`` node from the specified message content and
    /// optionally links it to existing graph nodes via ``EdgeType/relatesTo`` edges.
    ///
    /// - Parameters:
    ///   - messageId: The ID of the message to pin.
    ///   - targetNodeIds: Optional array of graph node IDs to link the insight to.
    /// - Returns: An array of ``GraphNode`` values that were created (typically one note node).
    /// - Throws: ``LKCError/nodeNotFound(id:)`` if the message cannot be found.
    public func pinToGraph(messageId: String, targetNodeIds: [String]?) async throws -> [GraphNode] {
        let enrichment = GraphEnrichment(db: db, graphEngine: graphEngine)
        return try await enrichment.pinMessage(
            messageId: messageId,
            targetNodeIds: targetNodeIds
        )
    }

    /// Retrieves the message history for a conversation.
    ///
    /// - Parameters:
    ///   - conversationId: The conversation ID.
    ///   - maxMessages: Maximum number of recent messages to return.
    /// - Returns: An array of ``Message`` values in chronological order.
    public func getHistory(conversationId: String, maxMessages: Int = 50) async throws -> [Message] {
        try await conversationManager.getHistory(conversationId: conversationId, maxMessages: maxMessages)
    }

    /// Lists conversations, optionally filtered by course.
    ///
    /// - Parameter courseId: A course ID to filter by, or `nil` to list all conversations.
    /// - Returns: An array of ``Conversation`` values ordered by most recently updated first.
    public func listConversations(courseId: String?) async throws -> [Conversation] {
        try await conversationManager.list(courseId: courseId)
    }
}

// MARK: - ConversationScope

/// Defines the scope for RAG retrieval in a Socratic conversation.
///
/// When set, the RAG pipeline limits its search to nodes belonging to the specified
/// course and/or topic, producing more focused and relevant context.
public struct ConversationScope: Sendable {
    /// The course to scope the conversation to, or `nil` for all courses.
    public let courseId: String?
    /// A specific topic node to focus on, or `nil` for the full course scope.
    public let topicNodeId: String?

    public init(courseId: String? = nil, topicNodeId: String? = nil) {
        self.courseId = courseId
        self.topicNodeId = topicNodeId
    }
}

// MARK: - SocraticResponse

/// The result of a single Socratic dialogue turn.
public struct SocraticResponse: Sendable {
    /// The assistant's response message, persisted to the database.
    public let message: Message
    /// Citations extracted from the response text, linked to retrieved sources.
    public let citations: [Citation]
    /// The conversation ID (useful when a new conversation was created).
    public let conversationId: String
    /// The source documents and graph nodes retrieved by the RAG pipeline.
    public let retrievedSources: [SearchResult]

    public init(
        message: Message,
        citations: [Citation],
        conversationId: String,
        retrievedSources: [SearchResult]
    ) {
        self.message = message
        self.citations = citations
        self.conversationId = conversationId
        self.retrievedSources = retrievedSources
    }
}
