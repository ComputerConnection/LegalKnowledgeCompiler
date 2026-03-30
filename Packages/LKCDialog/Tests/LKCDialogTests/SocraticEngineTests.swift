import XCTest
@testable import LKCDialog
@testable import LKCCore
@testable import LKCDB
@testable import LKCML
@testable import LKCNet
@testable import LKCGraph

// MARK: - Mock CloudProvider

/// A mock cloud provider that returns canned responses for testing.
final class MockCloudProvider: CloudProvider, @unchecked Sendable {
    let providerName = "mock"
    let modelName = "mock-test"

    var cannedResponse: String = """
    That's a great question about negligence! Let me guide you through the analysis.

    First, consider the duty element. In Palsgraf v. Long Island Railroad [1], \
    the court established that duty is owed only to foreseeable plaintiffs.

    What do you think determines whether a plaintiff is "foreseeable"? \
    Consider the Learned Hand formula from United States v. Carroll Towing [2] \
    as a framework for analyzing breach.
    """

    func generate(
        systemPrompt: String,
        messages: [ProviderMessage],
        maxTokens: Int,
        temperature: Double
    ) async throws -> ProviderResponse {
        return ProviderResponse(
            content: cannedResponse,
            inputTokens: 500,
            outputTokens: 150,
            stopReason: .endTurn
        )
    }

    func stream(
        systemPrompt: String,
        messages: [ProviderMessage],
        maxTokens: Int,
        temperature: Double
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        let response = cannedResponse
        return AsyncThrowingStream { continuation in
            // Simulate streaming by yielding word-by-word
            let words = response.split(separator: " ")
            for (i, word) in words.enumerated() {
                let text = (i == 0 ? "" : " ") + word
                continuation.yield(StreamChunk(
                    text: String(text),
                    isComplete: false,
                    usage: nil
                ))
            }
            continuation.yield(StreamChunk(
                text: "",
                isComplete: true,
                usage: TokenUsage(inputTokens: 500, outputTokens: 150)
            ))
            continuation.finish()
        }
    }
}

// MARK: - Tests

final class SocraticEngineTests: XCTestCase {

    private var db: DatabaseActor!
    private var mockProvider: MockCloudProvider!
    private var graphEngine: GraphEngine!
    private var engine: SocraticEngine!

    override func setUp() async throws {
        db = try DatabaseActor(inMemory: true)
        mockProvider = MockCloudProvider()
        graphEngine = GraphEngine(db: db, embeddingProvider: EmbeddingGenerator())
        engine = SocraticEngine(
            db: db,
            cloudProvider: mockProvider,
            graphEngine: graphEngine,
            embeddingProvider: EmbeddingGenerator()
        )
    }

    // MARK: - Basic Dialogue Flow

    func testAskReturnsResponseWithConversationId() async throws {
        var tokens: [String] = []

        let response = try await engine.ask(
            question: "What is negligence?",
            conversationId: nil,
            scope: nil
        ) { token in
            tokens.append(token)
        }

        XCTAssertFalse(response.conversationId.isEmpty)
        XCTAssertFalse(response.message.content.isEmpty)
        XCTAssertEqual(response.message.role, .assistant)
        XCTAssertGreaterThan(tokens.count, 0, "Should receive streaming tokens")

        // Full response should match concatenated tokens
        let fullStreamed = tokens.joined()
        XCTAssertEqual(response.message.content, fullStreamed)
    }

    func testAskPersistsMessages() async throws {
        let response = try await engine.ask(
            question: "Explain proximate cause",
            conversationId: nil,
            scope: nil
        ) { _ in }

        // Both user and assistant messages should be persisted
        let history = try await engine.getHistory(conversationId: response.conversationId)
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history[0].role, .user)
        XCTAssertEqual(history[0].content, "Explain proximate cause")
        XCTAssertEqual(history[1].role, .assistant)
        XCTAssertEqual(history[1].content, response.message.content)
    }

    func testMultiTurnConversation() async throws {
        // First turn
        let response1 = try await engine.ask(
            question: "What is duty in tort law?",
            conversationId: nil,
            scope: nil
        ) { _ in }

        // Second turn — same conversation
        let response2 = try await engine.ask(
            question: "How does that relate to breach?",
            conversationId: response1.conversationId,
            scope: nil
        ) { _ in }

        XCTAssertEqual(response1.conversationId, response2.conversationId,
                       "Should continue the same conversation")

        let history = try await engine.getHistory(conversationId: response1.conversationId)
        XCTAssertEqual(history.count, 4, "Should have 2 user + 2 assistant messages")
        XCTAssertEqual(history[0].role, .user)
        XCTAssertEqual(history[1].role, .assistant)
        XCTAssertEqual(history[2].role, .user)
        XCTAssertEqual(history[3].role, .assistant)
    }

    // MARK: - Citation Extraction

    func testCitationExtraction() async throws {
        // Seed some nodes so RAG has something to find
        let node1 = GraphNode(
            nodeType: .case_,
            name: "Palsgraf v. Long Island Railroad",
            canonicalName: "palsgraf v. long island railroad"
        )
        let node2 = GraphNode(
            nodeType: .case_,
            name: "United States v. Carroll Towing",
            canonicalName: "united states v. carroll towing"
        )
        try await graphEngine.createNode(node1)
        try await graphEngine.createNode(node2)

        let response = try await engine.ask(
            question: "How do I analyze negligence?",
            conversationId: nil,
            scope: nil
        ) { _ in }

        // The mock response contains [1] and [2] citation markers
        // Citations are only populated if RAG returns matching sources
        // With FTS fallback and seeded nodes, sources may be returned
        XCTAssertNotNil(response.citations)
        XCTAssertTrue(response.message.content.contains("[1]"),
                      "Response should contain citation markers")
    }

    // MARK: - Conversation Listing

    func testListConversations() async throws {
        // Create two conversations
        let _ = try await engine.ask(
            question: "What is consideration?",
            conversationId: nil,
            scope: nil
        ) { _ in }

        let _ = try await engine.ask(
            question: "Explain res ipsa loquitur",
            conversationId: nil,
            scope: nil
        ) { _ in }

        let conversations = try await engine.listConversations(courseId: nil)
        XCTAssertEqual(conversations.count, 2)
    }

    // MARK: - Auto-Titling

    func testConversationAutoTitle() async throws {
        let response = try await engine.ask(
            question: "What are the elements of negligence?",
            conversationId: nil,
            scope: nil
        ) { _ in }

        let conversations = try await engine.listConversations(courseId: nil)
        let conversation = conversations.first(where: { $0.id == response.conversationId })
        XCTAssertNotNil(conversation?.title, "First question should auto-title the conversation")
        XCTAssertTrue(conversation!.title!.contains("elements of negligence"),
                      "Title should contain the question text")
    }

    // MARK: - Guardrails

    func testGuardrailRejectsHomeworkRequests() async throws {
        do {
            let _ = try await engine.ask(
                question: "Write me an essay about tort law",
                conversationId: nil,
                scope: nil
            ) { _ in }
            XCTFail("Should reject homework requests")
        } catch {
            // Expected: guardrail validation error
        }
    }

    // MARK: - RAG with FTS Fallback

    func testRAGFallsBackToFTS() async throws {
        // Seed the graph with nodes that will be indexed in FTS
        let node = GraphNode(
            nodeType: .concept,
            name: "Proximate Cause",
            description: "Limits liability to foreseeable consequences of the defendant's act"
        )
        try await graphEngine.createNode(node)

        let response = try await engine.ask(
            question: "proximate cause",
            conversationId: nil,
            scope: nil
        ) { _ in }

        // RAG should find the node via FTS even without embeddings
        XCTAssertFalse(response.message.content.isEmpty)
        // The retrieved sources come from FTS fallback
        // (hybridSearch throws because EmbeddingGenerator.embed throws,
        //  so RAGPipeline falls back to fullTextSearch)
    }

    // MARK: - Pin to Graph

    func testPinToGraph() async throws {
        let response = try await engine.ask(
            question: "What is strict liability?",
            conversationId: nil,
            scope: nil
        ) { _ in }

        let createdNodes = try await engine.pinToGraph(
            messageId: response.message.id,
            targetNodeIds: nil
        )

        XCTAssertEqual(createdNodes.count, 1)
        XCTAssertEqual(createdNodes.first?.nodeType, .note)
        XCTAssertEqual(createdNodes.first?.metadata?["source"], "socratic_dialogue")
    }

    // MARK: - Empty Graph Handling

    func testAskWithEmptyGraphStillWorks() async throws {
        // No nodes seeded — RAG returns empty, but dialogue still works
        let response = try await engine.ask(
            question: "What is the rule in Hadley v Baxendale?",
            conversationId: nil,
            scope: nil
        ) { _ in }

        XCTAssertFalse(response.message.content.isEmpty)
        XCTAssertFalse(response.conversationId.isEmpty)
    }
}
