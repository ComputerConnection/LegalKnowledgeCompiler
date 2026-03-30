import Foundation

// MARK: - EmbeddingProvider

public protocol EmbeddingProvider: Sendable {
    func embed(_ text: String) async throws -> EmbeddingVector
    func embedBatch(_ texts: [String]) async throws -> [EmbeddingVector]
    var dimensions: Int { get }
    var modelId: String { get }
}
