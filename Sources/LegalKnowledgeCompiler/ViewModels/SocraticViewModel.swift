import Foundation
import SwiftUI
import LKCCore
import LKCDialog

@Observable
public final class SocraticViewModel {
    private let socraticEngine: SocraticEngine?

    public var conversations: [Conversation] = []
    public var messages: [Message] = []
    public var currentCitations: [Citation] = []
    public var isStreaming: Bool = false
    public var streamingText: String = ""
    public var currentConversationId: String?

    public init(socraticEngine: SocraticEngine?) {
        self.socraticEngine = socraticEngine
    }

    @MainActor
    public func loadConversations() async {
        guard let engine = socraticEngine else { return }
        do {
            conversations = try await engine.listConversations(courseId: nil)
        } catch {
            print("[SocraticViewModel] Failed to load conversations: \(error)")
        }
    }

    @MainActor
    public func selectConversation(id: String) async {
        guard let engine = socraticEngine else { return }
        currentConversationId = id
        currentCitations = []
        streamingText = ""

        do {
            messages = try await engine.getHistory(conversationId: id)
            if let lastAssistant = messages.last(where: { $0.role == .assistant }),
               let citations = lastAssistant.citations {
                currentCitations = citations
            }
        } catch {
            print("[SocraticViewModel] Failed to load conversation history: \(error)")
        }
    }

    @MainActor
    public func startNewConversation() {
        currentConversationId = nil
        messages = []
        currentCitations = []
        streamingText = ""
    }

    @MainActor
    public func ask(question: String) async {
        guard let engine = socraticEngine else { return }

        isStreaming = true
        streamingText = ""

        // Show user message immediately
        let userMsg = Message(
            id: UUID().uuidString,
            conversationId: currentConversationId ?? "pending",
            role: .user,
            content: question,
            citations: nil,
            tokenCount: nil,
            createdAt: Date(),
            sequence: messages.count
        )
        messages.append(userMsg)

        do {
            let response = try await engine.ask(
                question: question,
                conversationId: currentConversationId,
                scope: nil
            ) { [weak self] token in
                Task { @MainActor in
                    self?.streamingText += token
                }
            }

            currentConversationId = response.conversationId
            currentCitations = response.citations
            messages.append(response.message)

            isStreaming = false
            streamingText = ""

            await loadConversations()
        } catch {
            isStreaming = false
            streamingText = ""
            print("[SocraticViewModel] Error: \(error)")

            let errorMsg = Message(
                id: UUID().uuidString,
                conversationId: currentConversationId ?? "error",
                role: .assistant,
                content: "I encountered an error: \(error.localizedDescription)",
                citations: nil,
                tokenCount: nil,
                createdAt: Date(),
                sequence: messages.count
            )
            messages.append(errorMsg)
        }
    }
}
