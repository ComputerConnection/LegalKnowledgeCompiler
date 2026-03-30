import Foundation
import LKCCore

// MARK: - ClaudeProvider

/// A ``CloudProvider`` implementation for the Anthropic Messages API.
///
/// Supports both single-shot generation via ``generate(systemPrompt:messages:maxTokens:temperature:)``
/// and token-by-token streaming via ``stream(systemPrompt:messages:maxTokens:temperature:)``.
///
/// Marked `@unchecked Sendable` because the underlying ``CloudAPIClient`` is fully `Sendable`
/// and all other stored properties are immutable.
public final class ClaudeProvider: CloudProvider, @unchecked Sendable {

    // MARK: - Properties

    private let client: CloudAPIClient

    /// The provider identifier (always "anthropic").
    public let providerName: String = "anthropic"

    /// The model identifier used for API requests (e.g. "claude-sonnet-4-20250514").
    public let modelName: String

    // MARK: - Initialization

    /// Creates a new Claude provider.
    ///
    /// - Parameters:
    ///   - apiKey: The Anthropic API key.
    ///   - model: The model identifier. Defaults to "claude-sonnet-4-20250514".
    public init(apiKey: String, model: String = "claude-sonnet-4-20250514") {
        self.client = CloudAPIClient(
            baseURL: URL(string: "https://api.anthropic.com")!,
            apiKey: apiKey
        )
        self.modelName = model
    }

    // MARK: - CloudProvider Conformance

    /// Generates a complete response from the Claude API.
    ///
    /// Sends a non-streaming POST to `/v1/messages` and returns the full response
    /// once generation is complete.
    ///
    /// - Parameters:
    ///   - systemPrompt: The system-level instruction for the model.
    ///   - messages: The conversation history as an array of ``ProviderMessage``.
    ///   - maxTokens: The maximum number of tokens to generate.
    ///   - temperature: The sampling temperature (0.0 = deterministic, 1.0 = creative).
    /// - Returns: A ``ProviderResponse`` containing the generated text and usage statistics.
    /// - Throws: ``LKCError`` variants propagated from ``CloudAPIClient``.
    public func generate(
        systemPrompt: String,
        messages: [ProviderMessage],
        maxTokens: Int,
        temperature: Double
    ) async throws -> ProviderResponse {
        let requestBody = AnthropicRequest(
            model: modelName,
            maxTokens: maxTokens,
            system: systemPrompt,
            messages: messages.map { AnthropicMessage(role: $0.role.rawValue, content: $0.content) },
            temperature: temperature,
            stream: false
        )

        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let bodyData = try encoder.encode(requestBody)

        let responseData = try await client.post(path: "/v1/messages", body: bodyData)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let apiResponse = try decoder.decode(AnthropicResponse.self, from: responseData)

        let text = apiResponse.content
            .filter { $0.type == "text" }
            .map(\.text)
            .joined()

        let stopReason: StopReason
        switch apiResponse.stopReason {
        case "end_turn":
            stopReason = .endTurn
        case "max_tokens":
            stopReason = .maxTokens
        case "stop_sequence":
            stopReason = .stopSequence
        default:
            stopReason = .endTurn
        }

        return ProviderResponse(
            content: text,
            inputTokens: apiResponse.usage.inputTokens ?? 0,
            outputTokens: apiResponse.usage.outputTokens ?? 0,
            stopReason: stopReason
        )
    }

    /// Streams a response from the Claude API token-by-token.
    ///
    /// Sends a streaming POST to `/v1/messages` with `stream: true` and yields
    /// ``StreamChunk`` values as SSE events arrive.
    ///
    /// - Parameters:
    ///   - systemPrompt: The system-level instruction for the model.
    ///   - messages: The conversation history as an array of ``ProviderMessage``.
    ///   - maxTokens: The maximum number of tokens to generate.
    ///   - temperature: The sampling temperature.
    /// - Returns: An ``AsyncThrowingStream`` of ``StreamChunk`` values.
    public func stream(
        systemPrompt: String,
        messages: [ProviderMessage],
        maxTokens: Int,
        temperature: Double
    ) -> AsyncThrowingStream<StreamChunk, Error> {
        let requestBody = AnthropicRequest(
            model: modelName,
            maxTokens: maxTokens,
            system: systemPrompt,
            messages: messages.map { AnthropicMessage(role: $0.role.rawValue, content: $0.content) },
            temperature: temperature,
            stream: true
        )

        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase

        guard let bodyData = try? encoder.encode(requestBody) else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: LKCError.networkError("Failed to encode request body"))
            }
        }

        let dataStream = client.streamPost(path: "/v1/messages", body: bodyData)

        return AsyncThrowingStream { continuation in
            Task {
                let decoder = JSONDecoder()
                decoder.keyDecodingStrategy = .convertFromSnakeCase

                do {
                    for try await data in dataStream {
                        guard let event = try? decoder.decode(AnthropicStreamEvent.self, from: data) else {
                            continue
                        }

                        switch event.type {
                        case "content_block_delta":
                            if let delta = event.delta, delta.type == "text_delta" {
                                let chunk = StreamChunk(
                                    text: delta.text ?? "",
                                    isComplete: false,
                                    usage: nil
                                )
                                continuation.yield(chunk)
                            }

                        case "message_delta":
                            let usage: TokenUsage?
                            if let eventUsage = event.usage {
                                usage = TokenUsage(
                                    inputTokens: eventUsage.inputTokens ?? 0,
                                    outputTokens: eventUsage.outputTokens ?? 0
                                )
                            } else {
                                usage = nil
                            }
                            let chunk = StreamChunk(
                                text: "",
                                isComplete: false,
                                usage: usage
                            )
                            continuation.yield(chunk)

                        case "message_stop":
                            let finalChunk = StreamChunk(
                                text: "",
                                isComplete: true,
                                usage: nil
                            )
                            continuation.yield(finalChunk)

                        default:
                            // Ignore ping, message_start, content_block_start,
                            // content_block_stop, and other event types.
                            break
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}

// MARK: - Anthropic API Request/Response Models

/// The JSON body sent to the Anthropic Messages API.
private struct AnthropicRequest: Encodable {
    let model: String
    let maxTokens: Int
    let system: String
    let messages: [AnthropicMessage]
    let temperature: Double
    let stream: Bool
}

/// A single message in the Anthropic conversation format.
private struct AnthropicMessage: Codable {
    let role: String
    let content: String
}

/// The top-level response from a non-streaming Messages API call.
private struct AnthropicResponse: Decodable {
    let id: String
    let type: String
    let role: String
    let content: [AnthropicContentBlock]
    let stopReason: String?
    let usage: AnthropicUsage
}

/// A content block within an Anthropic response.
private struct AnthropicContentBlock: Decodable {
    let type: String
    let text: String
}

/// Token usage statistics from the Anthropic API.
private struct AnthropicUsage: Decodable {
    let inputTokens: Int?
    let outputTokens: Int?
}

/// A single event in the Anthropic SSE stream.
private struct AnthropicStreamEvent: Decodable {
    let type: String
    let delta: AnthropicStreamDelta?
    let usage: AnthropicUsage?
}

/// The delta payload within a streaming content_block_delta event.
private struct AnthropicStreamDelta: Decodable {
    let type: String
    let text: String?
}
