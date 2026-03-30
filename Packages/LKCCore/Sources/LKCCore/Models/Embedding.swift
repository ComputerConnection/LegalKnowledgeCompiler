import Foundation

// MARK: - EmbeddingVector

public struct EmbeddingVector: Sendable {
    public let values: [Float]

    public var dimensions: Int {
        values.count
    }

    public init(values: [Float]) {
        self.values = values
    }

    /// Computes the cosine similarity between this vector and another.
    ///
    /// Cosine similarity = (A . B) / (||A|| * ||B||)
    ///
    /// Returns a value between -1.0 and 1.0, where 1.0 indicates identical direction,
    /// 0.0 indicates orthogonality, and -1.0 indicates opposite direction.
    public func cosineSimilarity(to other: EmbeddingVector) -> Float {
        guard dimensions == other.dimensions, dimensions > 0 else {
            return 0.0
        }

        var dotProduct: Float = 0.0
        var magnitudeA: Float = 0.0
        var magnitudeB: Float = 0.0

        for i in 0..<dimensions {
            dotProduct += values[i] * other.values[i]
            magnitudeA += values[i] * values[i]
            magnitudeB += other.values[i] * other.values[i]
        }

        let denominator = sqrtf(magnitudeA) * sqrtf(magnitudeB)

        guard denominator > 0 else {
            return 0.0
        }

        return dotProduct / denominator
    }
}
