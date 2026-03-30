import Foundation
import LKCCore

// MARK: - EmbeddingGenerator

/// Generates dense vector embeddings for text using a local MLX model.
///
/// Conforms to ``EmbeddingProvider`` from LKCCore and targets the `nomic-embed-text`
/// model architecture, which produces 768-dimensional embeddings suitable for
/// semantic search and similarity computation.
///
/// The current implementation is a stub that throws ``LKCError/notImplemented(feature:)``.
/// The real implementation will load `nomic-embed-text` weights via `mlx-swift` and
/// perform on-device inference to produce embeddings without network access.
public struct EmbeddingGenerator: EmbeddingProvider, Sendable {

    // MARK: - EmbeddingProvider Properties

    /// The dimensionality of the embedding vectors produced by this generator.
    /// `nomic-embed-text` produces 768-dimensional vectors.
    public let dimensions: Int = 768

    /// The model identifier used for this embedding generator.
    public let modelId: String = "nomic-embed-text"

    // MARK: - Initialization

    public init() {}

    // MARK: - EmbeddingProvider Conformance

    /// Generates an embedding vector for a single text input.
    ///
    /// - Parameter text: The text to embed.
    /// - Returns: An ``EmbeddingVector`` with 768 dimensions.
    /// - Throws: ``LKCError/notImplemented(feature:)`` in the current stub.
    public func embed(_ text: String) async throws -> EmbeddingVector {
        throw LKCError.notImplemented(feature: "MLX embedding generation")
    }

    /// Generates embedding vectors for a batch of text inputs.
    ///
    /// Batching allows more efficient GPU utilization compared to embedding
    /// texts one at a time.
    ///
    /// - Parameter texts: An array of texts to embed.
    /// - Returns: An array of ``EmbeddingVector`` values, one per input text.
    /// - Throws: ``LKCError/notImplemented(feature:)`` in the current stub.
    public func embedBatch(_ texts: [String]) async throws -> [EmbeddingVector] {
        throw LKCError.notImplemented(feature: "MLX batch embedding")
    }
}
