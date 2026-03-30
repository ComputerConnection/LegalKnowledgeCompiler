import Foundation
import LKCCore

// MARK: - MLXActor

/// An actor that serializes all MLX model inference to prevent GPU contention.
///
/// All model operations -- loading, embedding generation, entity extraction,
/// and classification -- are funneled through this actor to ensure that only
/// one GPU operation executes at a time.
public actor MLXActor {

    // MARK: - Properties

    private var modelManager: ModelManager?
    private let embeddingGenerator: EmbeddingGenerator
    private let entityExtractionService: EntityExtractionService
    private let documentClassifier: DocumentClassifier
    private let courseClassifier: CourseClassifier

    // MARK: - Initialization

    public init() {
        self.embeddingGenerator = EmbeddingGenerator()
        self.entityExtractionService = EntityExtractionService()
        self.documentClassifier = DocumentClassifier()
        self.courseClassifier = CourseClassifier()
    }

    // MARK: - Model Lifecycle

    /// Loads a model from the given path.
    ///
    /// - Parameters:
    ///   - modelId: A unique identifier for the model (e.g. "nomic-embed-text").
    ///   - modelPath: The local filesystem URL where the model weights are stored.
    /// - Throws: ``LKCError/modelDownloadFailed(_:)`` if the model files cannot be read.
    public func loadModel(modelId: String, modelPath: URL) async throws {
        let manager = ModelManager()
        try manager.loadModel(modelId: modelId, path: modelPath)
        self.modelManager = manager
    }

    /// Returns whether a model is currently loaded and ready for inference.
    public func isModelLoaded() -> Bool {
        guard let manager = modelManager else { return false }
        return manager.isLoaded()
    }

    // MARK: - Embedding

    /// Generates an embedding vector for a single text input.
    ///
    /// - Parameter text: The input text to embed.
    /// - Returns: An ``EmbeddingVector`` containing the dense vector representation.
    /// - Throws: ``LKCError/modelNotLoaded`` if no model is loaded,
    ///           ``LKCError/notImplemented(feature:)`` until MLX inference is wired up.
    public func generateEmbedding(text: String) async throws -> EmbeddingVector {
        guard isModelLoaded() else {
            throw LKCError.modelNotLoaded
        }
        return try await embeddingGenerator.embed(text)
    }

    /// Generates embedding vectors for multiple texts in a single batch.
    ///
    /// - Parameter texts: An array of input texts to embed.
    /// - Returns: An array of ``EmbeddingVector`` values, one per input text.
    /// - Throws: ``LKCError/modelNotLoaded`` if no model is loaded.
    public func generateEmbeddings(texts: [String]) async throws -> [EmbeddingVector] {
        guard isModelLoaded() else {
            throw LKCError.modelNotLoaded
        }
        return try await embeddingGenerator.embedBatch(texts)
    }

    // MARK: - Entity Extraction

    /// Extracts legal entities (cases, statutes, concepts) from the given text.
    ///
    /// - Parameter text: The input text to analyze.
    /// - Returns: An array of ``ExtractedEntity`` values found in the text.
    /// - Throws: ``LKCError/modelNotLoaded`` if no model is loaded.
    public func extractEntities(text: String) async throws -> [ExtractedEntity] {
        // Regex-based extraction works without a loaded model.
        // When MLX is available, this will use model-based extraction for higher accuracy.
        return try await entityExtractionService.extract(from: text)
    }

    // MARK: - Classification

    /// Classifies a document by its content into a ``DocumentType``.
    ///
    /// - Parameter text: The full or partial text content of the document.
    /// - Returns: The predicted ``DocumentType``.
    /// - Throws: ``LKCError/modelNotLoaded`` if no model is loaded.
    public func classifyDocument(text: String) async throws -> DocumentType {
        // Heuristic classification fallback when model is not loaded.
        if !isModelLoaded() {
            return heuristicClassify(text: text)
        }
        return try await documentClassifier.classify(text: text)
    }

    /// Simple keyword-based document classification when MLX is unavailable.
    private func heuristicClassify(text: String) -> DocumentType {
        let lowered = text.lowercased()
        let first500 = String(lowered.prefix(500))

        if first500.contains("brief") || (first500.contains("v.") && first500.contains("facts")) {
            return .caseBrief
        }
        if first500.contains("outline") || first500.contains("table of contents") {
            return .outline
        }
        if first500.contains("syllabus") || (first500.contains("office hours") && first500.contains("grading")) {
            return .syllabus
        }
        if first500.contains("class notes") || first500.contains("lecture") {
            return .classNotes
        }
        if first500.contains("chapter") || first500.contains("reading") {
            return .reading
        }
        return .unknown
    }

    /// Suggests which existing course a piece of text belongs to.
    ///
    /// - Parameters:
    ///   - text: The text content to classify.
    ///   - existingCourses: The current list of courses to match against.
    /// - Returns: The course ID of the best match, or `nil` if no match is confident enough.
    /// - Throws: ``LKCError/modelNotLoaded`` if no model is loaded.
    public func classifyCourse(text: String, existingCourses: [Course]) async throws -> String? {
        guard isModelLoaded() else {
            throw LKCError.modelNotLoaded
        }
        return try await courseClassifier.classify(text: text, existingCourses: existingCourses)
    }
}
