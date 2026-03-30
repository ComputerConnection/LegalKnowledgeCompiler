import Foundation

// MARK: - StreamingResponse

/// Represents a single chunk in a streaming response from a cloud AI provider.
///
/// As tokens arrive from the SSE stream, each chunk carries the incremental text
/// and metadata about whether the response is complete and how many tokens have
/// been consumed.
///
/// This type is complementary to ``StreamChunk`` from LKCCore. While ``StreamChunk``
/// is the protocol-level abstraction yielded by ``CloudProvider/stream(...)``,
/// ``StreamingResponse`` is a higher-level type used within LKCNet for internal
/// processing before conversion to ``StreamChunk``.
public struct StreamingResponse: Sendable {

    /// The incremental text content received in this chunk.
    /// May be empty for metadata-only chunks (e.g. final usage report).
    public let text: String

    /// Whether this chunk represents the end of the response stream.
    /// When `true`, no further chunks will follow.
    public let isComplete: Bool

    /// The total number of input tokens consumed, if reported by the provider.
    /// Typically only available in the final chunk.
    public let inputTokens: Int?

    /// The total number of output tokens generated, if reported by the provider.
    /// Typically only available in the final chunk.
    public let outputTokens: Int?

    // MARK: - Initialization

    /// Creates a new streaming response chunk.
    ///
    /// - Parameters:
    ///   - text: The incremental text content.
    ///   - isComplete: Whether this is the final chunk in the stream.
    ///   - inputTokens: The cumulative input token count, if available.
    ///   - outputTokens: The cumulative output token count, if available.
    public init(
        text: String,
        isComplete: Bool,
        inputTokens: Int? = nil,
        outputTokens: Int? = nil
    ) {
        self.text = text
        self.isComplete = isComplete
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }
}
