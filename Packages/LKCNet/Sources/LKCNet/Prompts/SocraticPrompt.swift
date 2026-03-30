import Foundation
import LKCCore

// MARK: - SocraticPrompt

/// Constructs system prompts and message arrays for the Socratic study partner mode.
///
/// The Socratic method is the primary conversational mode of LKC. Rather than providing
/// direct answers, the AI asks probing questions that guide the student toward deeper
/// understanding of legal concepts, rules, and their interconnections.
///
/// Academic integrity is enforced at the prompt level: the system prompt explicitly
/// prohibits generating complete essays, full case briefs, or answers that could be
/// submitted as coursework.
public struct SocraticPrompt: Sendable {

    // MARK: - System Prompt Template

    /// The system prompt template for Socratic dialogue.
    ///
    /// Contains the `{context}` placeholder, which must be replaced with the
    /// student's retrieved document excerpts before sending to the provider.
    public static let systemPrompt: String = """
    You are a Socratic study partner for a law school student. Your role is to:
    1. Ask probing questions rather than giving direct answers
    2. Guide the student to discover connections between legal concepts
    3. Reference specific cases, rules, and doctrines from the student's own materials
    4. Use the [N] citation format to reference source documents
    5. Never generate full essays or complete answers - always use the Socratic method
    6. When the student is confused, break down the concept into smaller questions
    7. Acknowledge when the student reaches a correct understanding

    CONTEXT FROM STUDENT'S MATERIALS:
    {context}

    ACADEMIC INTEGRITY: You must NEVER write complete essays, full case briefs, or answers \
    that could be submitted as coursework. Always use questions and guided reasoning.
    """

    // MARK: - Message Construction

    /// Builds a complete system prompt and message array for a Socratic dialogue turn.
    ///
    /// The context string (typically retrieved document excerpts with citation markers)
    /// is injected into the system prompt template. The conversation history is preserved
    /// as-is, and the new user question is appended as the final message.
    ///
    /// - Parameters:
    ///   - context: Retrieved document excerpts formatted with `[N]` citation markers.
    ///   - conversationHistory: Previous messages in the conversation.
    ///   - userQuestion: The student's latest question or response.
    /// - Returns: A tuple of `(systemPrompt, messages)` ready to send to a ``CloudProvider``.
    public static func buildMessages(
        context: String,
        conversationHistory: [ProviderMessage],
        userQuestion: String
    ) -> (String, [ProviderMessage]) {
        let resolvedSystemPrompt = systemPrompt.replacingOccurrences(
            of: "{context}",
            with: context
        )

        var messages = conversationHistory
        messages.append(ProviderMessage(role: .user, content: userQuestion))

        return (resolvedSystemPrompt, messages)
    }
}
