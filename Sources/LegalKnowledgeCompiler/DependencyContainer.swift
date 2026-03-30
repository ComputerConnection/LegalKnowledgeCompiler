import Foundation
import SwiftUI
import LKCCore
import LKCDB
import LKCML
import LKCNet
import LKCGraph
import LKCIngest
import LKCDialog
import LKCOutline

@Observable
public final class DependencyContainer {
    // MARK: - Infrastructure

    public let db: DatabaseActor
    public let mlx: MLXActor
    public let cloudProvider: (any CloudProvider)?

    // MARK: - Engines

    public let graphEngine: GraphEngine
    public let ingestionPipeline: IngestionPipeline
    public let socraticEngine: SocraticEngine?
    public let outlineEngine: OutlineEngine?

    // MARK: - ViewModels

    public let libraryViewModel: LibraryViewModel
    public let graphViewModel: GraphViewModel
    public let socraticViewModel: SocraticViewModel
    public let outlineViewModel: OutlineViewModel
    public let onboardingViewModel: OnboardingViewModel

    // MARK: - State

    public var isOnboardingComplete: Bool = false
    public var hasAPIKey: Bool = false

    public init() {
        // 1. Infrastructure layer
        let appSupportURL = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!.appendingPathComponent("LegalKnowledgeCompiler")

        // Create app support directory if needed
        try? FileManager.default.createDirectory(
            at: appSupportURL,
            withIntermediateDirectories: true
        )

        let dbPath = appSupportURL.appendingPathComponent("lkc.sqlite").path

        // Initialize database (fall back to in-memory if file access fails)
        let database: DatabaseActor
        do {
            database = try DatabaseActor(path: dbPath)
        } catch {
            print("[DependencyContainer] Failed to open database at \(dbPath): \(error)")
            print("[DependencyContainer] Falling back to in-memory database")
            database = try! DatabaseActor(inMemory: true)
        }
        self.db = database

        // MLX actor for local inference
        let mlxActor = MLXActor()
        self.mlx = mlxActor

        // Embedding provider (local via MLX)
        let embeddingProvider = EmbeddingGenerator()

        // 2. Cloud provider (requires API key)
        // TODO: Read API key from Keychain
        let apiKey = ProcessInfo.processInfo.environment["CLAUDE_API_KEY"]
        if let key = apiKey, !key.isEmpty {
            let provider = ClaudeProvider(apiKey: key)
            self.cloudProvider = provider
            self.hasAPIKey = true
        } else {
            self.cloudProvider = nil
            self.hasAPIKey = false
        }

        // 3. Engine layer
        let graph = GraphEngine(db: database, embeddingProvider: embeddingProvider)
        self.graphEngine = graph

        let ingestion = IngestionPipeline(db: database, mlx: mlxActor, graphEngine: graph)
        self.ingestionPipeline = ingestion

        if let provider = cloudProvider {
            let socratic = SocraticEngine(
                db: database,
                cloudProvider: provider,
                graphEngine: graph,
                embeddingProvider: embeddingProvider
            )
            self.socraticEngine = socratic

            let outline = OutlineEngine(
                db: database,
                cloudProvider: provider,
                graphEngine: graph
            )
            self.outlineEngine = outline
        } else {
            self.socraticEngine = nil
            self.outlineEngine = nil
        }

        // 4. ViewModel layer
        self.libraryViewModel = LibraryViewModel(db: database, graphEngine: graph)
        self.graphViewModel = GraphViewModel(graphEngine: graph)
        self.socraticViewModel = SocraticViewModel(socraticEngine: socraticEngine)
        self.outlineViewModel = OutlineViewModel(outlineEngine: outlineEngine, db: database)
        self.onboardingViewModel = OnboardingViewModel(
            ingestionPipeline: ingestion,
            db: database
        )
    }
}
