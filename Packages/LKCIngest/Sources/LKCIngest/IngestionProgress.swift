import Foundation
import Observation

// MARK: - IngestionProgress

/// An observable model that tracks the progress of a document ingestion operation.
///
/// The UI layer binds to this object's published properties to display real-time
/// progress information during batch ingestion. Call ``handle(event:)`` from the
/// ``IngestionPipeline`` progress callback to update the state.
///
/// ## Usage
/// ```swift
/// let progress = IngestionProgress()
/// let result = try await pipeline.ingest(files: urls) { event in
///     Task { @MainActor in
///         progress.handle(event: event)
///     }
/// }
/// ```
///
/// In SwiftUI, observe the properties directly:
/// ```swift
/// Text("\(progress.completedFiles) of \(progress.totalFiles) files processed")
/// ProgressView(value: progress.percentComplete, total: 100)
/// ```
@Observable
public final class IngestionProgress {
    /// The name of the file currently being processed.
    public var currentFile: String = ""

    /// The number of files that have been successfully processed or have failed.
    public var completedFiles: Int = 0

    /// The total number of files in the current batch.
    public var totalFiles: Int = 0

    /// The overall completion percentage (0.0 to 100.0).
    public var percentComplete: Double = 0

    /// A chronological log of all ingestion events.
    public var events: [IngestionEvent] = []

    /// Whether an ingestion operation is currently in progress.
    public var isProcessing: Bool = false

    /// The final result, populated when ingestion completes.
    public var result: IngestionResult?

    /// The number of files that failed processing.
    public var failedFiles: Int = 0

    /// The number of entities extracted so far across all files.
    public var totalEntitiesExtracted: Int = 0

    public init() {}

    /// Processes an ``IngestionEvent`` and updates the observable state accordingly.
    ///
    /// This method should be called from the progress callback of
    /// ``IngestionPipeline/ingest(files:progress:)``. If updating UI, ensure
    /// this is called on the main actor.
    ///
    /// - Parameter event: The ingestion event to process.
    public func handle(event: IngestionEvent) {
        events.append(event)

        switch event {
        case .fileStarted(let filename):
            currentFile = filename
            isProcessing = true

        case .fileCompleted(_, let entities):
            totalEntitiesExtracted += entities

        case .fileFailed:
            failedFiles += 1

        case .overallProgress(let completed, let total, let percent):
            completedFiles = completed
            totalFiles = total
            percentComplete = percent

        case .completed(let ingestionResult):
            result = ingestionResult
            isProcessing = false
            currentFile = ""
        }
    }

    /// Resets all progress state for a new ingestion operation.
    public func reset() {
        currentFile = ""
        completedFiles = 0
        totalFiles = 0
        percentComplete = 0
        events = []
        isProcessing = false
        result = nil
        failedFiles = 0
        totalEntitiesExtracted = 0
    }
}
