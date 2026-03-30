import Foundation
import LKCCore

// MARK: - ModelManager

/// Manages the lifecycle of local MLX models including loading, caching, and state tracking.
///
/// This class is marked `@unchecked Sendable` because its mutable state is only ever
/// accessed through the serializing ``MLXActor``. Direct usage outside the actor is unsafe.
///
/// In the current stub implementation, `loadModel` records the model identifier and path
/// without performing actual MLX weight loading. The real implementation will use
/// `mlx-swift` APIs to load model weights into GPU memory.
public final class ModelManager: @unchecked Sendable {

    // MARK: - Properties

    private var loadedModelId: String?
    private var loadedModelPath: URL?

    // MARK: - Initialization

    public init() {}

    // MARK: - Public API

    /// Loads a model from the specified path.
    ///
    /// - Parameters:
    ///   - modelId: A unique identifier for the model (e.g. "nomic-embed-text").
    ///   - path: The local filesystem URL where the model weights reside.
    /// - Throws: ``LKCError/modelDownloadFailed(_:)`` if the path does not exist or is unreadable.
    public func loadModel(modelId: String, path: URL) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: path.path) else {
            throw LKCError.modelDownloadFailed("Model path does not exist: \(path.path)")
        }

        // Stub: actual MLX weight loading will be implemented when inference is wired up.
        // For now, store the model identity so that `isLoaded()` returns true.
        self.loadedModelId = modelId
        self.loadedModelPath = path
    }

    /// Returns `true` when a model has been successfully loaded and is ready for inference.
    public func isLoaded() -> Bool {
        return loadedModelId != nil
    }

    /// The identifier of the currently loaded model, or `nil` if no model is loaded.
    public var currentModelId: String? {
        return loadedModelId
    }

    /// The filesystem path of the currently loaded model, or `nil` if no model is loaded.
    public var currentModelPath: URL? {
        return loadedModelPath
    }
}
