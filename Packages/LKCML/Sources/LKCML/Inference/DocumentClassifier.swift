import Foundation
import LKCCore

// MARK: - DocumentClassifier

/// Classifies document content into a ``DocumentType`` using local ML inference.
///
/// Examines the text content of a document and predicts whether it is a case brief,
/// class notes, outline, syllabus, reading assignment, or unknown type.
///
/// The current implementation is a stub that throws ``LKCError/notImplemented(feature:)``.
/// The real implementation will use an MLX classification model to analyze document
/// structure and vocabulary for accurate type prediction.
public struct DocumentClassifier: Sendable {

    // MARK: - Initialization

    public init() {}

    // MARK: - Classification

    /// Classifies the given text into a ``DocumentType``.
    ///
    /// - Parameter text: The full or partial text content of the document to classify.
    /// - Returns: The predicted ``DocumentType``.
    /// - Throws: ``LKCError/notImplemented(feature:)`` in the current stub.
    public func classify(text: String) async throws -> DocumentType {
        throw LKCError.notImplemented(feature: "MLX document classification")
    }
}
