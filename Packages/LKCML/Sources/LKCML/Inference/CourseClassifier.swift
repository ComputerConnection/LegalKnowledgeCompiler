import Foundation
import LKCCore

// MARK: - CourseClassifier

/// Classifies text into one of the student's existing courses using local ML inference.
///
/// Given a piece of text (e.g. from a newly ingested document) and the list of courses
/// the student has created, this classifier predicts which course the text most likely
/// belongs to by comparing semantic content.
///
/// The current implementation is a stub that throws ``LKCError/notImplemented(feature:)``.
/// The real implementation will use MLX embeddings to compute similarity between the
/// input text and representative embeddings for each course.
public struct CourseClassifier: Sendable {

    // MARK: - Initialization

    public init() {}

    // MARK: - Classification

    /// Classifies the given text into one of the existing courses.
    ///
    /// - Parameters:
    ///   - text: The text content to classify.
    ///   - existingCourses: The student's current list of courses.
    /// - Returns: The `id` of the best-matching ``Course``, or `nil` if no course
    ///            matches with sufficient confidence.
    /// - Throws: ``LKCError/notImplemented(feature:)`` in the current stub.
    public func classify(text: String, existingCourses: [Course]) async throws -> String? {
        throw LKCError.notImplemented(feature: "MLX course classification")
    }
}
