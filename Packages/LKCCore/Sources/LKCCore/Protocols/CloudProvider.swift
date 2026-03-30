import Foundation

// MARK: - CloudProvider

public protocol CloudProvider: Sendable {
    func generate(
        systemPrompt: String,
        messages: [ProviderMessage],
        maxTokens: Int,
        temperature: Double
    ) async throws -> ProviderResponse

    func stream(
        systemPrompt: String,
        messages: [ProviderMessage],
        maxTokens: Int,
        temperature: Double
    ) -> AsyncThrowingStream<StreamChunk, Error>

    var providerName: String { get }
    var modelName: String { get }
}

// MARK: - ProviderMessage

public struct ProviderMessage: Sendable, Codable {
    public let role: MessageRole
    public let content: String

    public init(role: MessageRole, content: String) {
        self.role = role
        self.content = content
    }
}

// MARK: - ProviderResponse

public struct ProviderResponse: Sendable {
    public let content: String
    public let inputTokens: Int
    public let outputTokens: Int
    public let stopReason: StopReason

    public init(
        content: String,
        inputTokens: Int,
        outputTokens: Int,
        stopReason: StopReason
    ) {
        self.content = content
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.stopReason = stopReason
    }
}

// MARK: - StopReason

public enum StopReason: String, Sendable, Codable {
    case endTurn = "end_turn"
    case maxTokens = "max_tokens"
    case stopSequence = "stop_sequence"
}

// MARK: - StreamChunk

public struct StreamChunk: Sendable {
    public let text: String
    public let isComplete: Bool
    public let usage: TokenUsage?

    public init(text: String, isComplete: Bool, usage: TokenUsage? = nil) {
        self.text = text
        self.isComplete = isComplete
        self.usage = usage
    }
}

// MARK: - TokenUsage

public struct TokenUsage: Sendable {
    public let inputTokens: Int
    public let outputTokens: Int

    public init(inputTokens: Int, outputTokens: Int) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }
}
