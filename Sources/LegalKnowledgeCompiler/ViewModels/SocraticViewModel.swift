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
    public func startNewConversation() {
        currentConversationId = nil
        messages = []
        currentCitations = []
        streamingText = ""
    }

    @MainActor
    public func ask(question: String, conversationId: String?) async {
        guard let engine = socraticEngine else { return }

        isStreaming = true
        streamingText = ""

        do {
            let response = try await engine.ask(
                question: question,
                conversationId: conversationId ?? currentConversationId,
                scope: nil
            ) { [weak self] token in
                Task { @MainActor in
                    self?.streamingText += token
                }
            }

            currentConversationId = response.conversationId
            currentCitations = response.citations

            // Reload messages for this conversation
            if let convo = try? await engine.listConversations(courseId: nil)
                .first(where: { $0.id == response.conversationId }) {
                // Refresh conversations list
                await loadConversations()
            }

            // Add messages directly
            let userMsg = Message(
                id: UUID().uuidString,
                conversationId: response.conversationId,
                role: .user,
                content: question,
                citations: nil,
                tokenCount: nil,
                createdAt: Date(),
                sequence: messages.count
            )
            messages.append(userMsg)
            messages.append(response.message)

            isStreaming = false
            streamingText = ""
        } catch {
            isStreaming = false
            streamingText = ""
            print("[SocraticViewModel] Error: \(error)")

            // Show error as assistant message
            let errorMsg = Message(
                id: UUID().uuidString,
                conversationId: conversationId ?? "error",
                role: .assistant,
                content: "I encountered an error: \(error.localizedDescription)",
                citations: nil,
                tokenCount: nil,
                createdAt: Date(),
                sequence: messages.count + 1
            )
            messages.append(errorMsg)
        }
    }
}
