import Foundation
import SwiftUI
import LKCCore
import LKCDB
import LKCIngest

@Observable
public final class OnboardingViewModel {
    private let ingestionPipeline: IngestionPipeline
    private let db: DatabaseActor

    public var progress = IngestionProgress()
    public var detectedCourses: [DetectedCourse] = []
    public var isComplete: Bool = false

    public init(ingestionPipeline: IngestionPipeline, db: DatabaseActor) {
        self.ingestionPipeline = ingestionPipeline
        self.db = db
    }

    @MainActor
    public func startIngestion(files: [URL]) async {
        progress.isProcessing = true
        progress.totalFiles = files.count

        do {
            let result = try await ingestionPipeline.ingest(files: files) { [weak self] event in
                Task { @MainActor in
                    self?.progress.handle(event: event)
                }
            }

            detectedCourses = result.coursesDetected
            progress.isProcessing = false
            isComplete = true
        } catch {
            print("[OnboardingViewModel] Ingestion failed: \(error)")
            progress.isProcessing = false
        }
    }
}
