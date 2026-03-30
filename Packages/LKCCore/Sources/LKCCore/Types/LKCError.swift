import Foundation

// MARK: - LKCError

public enum LKCError: Error, LocalizedError {
    // Database
    case databaseError(String)
    case migrationFailed(version: Int, reason: String)

    // Ingestion
    case unsupportedFileType(String)
    case parseError(filename: String, reason: String)
    case duplicateDocument(hash: String)

    // ML
    case modelNotLoaded
    case modelDownloadFailed(String)
    case inferenceError(String)

    // Network
    case apiKeyMissing
    case networkError(String)
    case rateLimited(retryAfter: TimeInterval?)
    case providerError(provider: String, message: String)

    // Graph
    case nodeNotFound(id: String)
    case edgeNotFound(id: String)
    case invalidEdge(reason: String)

    // Outline
    case outlineGenerationFailed(String)
    case exportFailed(format: String, reason: String)

    // General
    case notImplemented(feature: String)

    public var errorDescription: String? {
        switch self {
        // Database
        case .databaseError(let message):
            return "Database error: \(message)"
        case .migrationFailed(let version, let reason):
            return "Database migration to version \(version) failed: \(reason)"

        // Ingestion
        case .unsupportedFileType(let fileType):
            return "Unsupported file type: \(fileType)"
        case .parseError(let filename, let reason):
            return "Failed to parse '\(filename)': \(reason)"
        case .duplicateDocument(let hash):
            return "A document with the same content already exists (hash: \(hash))"

        // ML
        case .modelNotLoaded:
            return "The ML model has not been loaded. Please wait for model initialization to complete."
        case .modelDownloadFailed(let message):
            return "Failed to download ML model: \(message)"
        case .inferenceError(let message):
            return "ML inference error: \(message)"

        // Network
        case .apiKeyMissing:
            return "API key is missing. Please configure your API key in Settings."
        case .networkError(let message):
            return "Network error: \(message)"
        case .rateLimited(let retryAfter):
            if let retryAfter {
                return "Rate limited by the API provider. Please retry after \(Int(retryAfter)) seconds."
            }
            return "Rate limited by the API provider. Please try again later."
        case .providerError(let provider, let message):
            return "\(provider) error: \(message)"

        // Graph
        case .nodeNotFound(let id):
            return "Graph node not found with id: \(id)"
        case .edgeNotFound(let id):
            return "Graph edge not found with id: \(id)"
        case .invalidEdge(let reason):
            return "Invalid graph edge: \(reason)"

        // Outline
        case .outlineGenerationFailed(let message):
            return "Outline generation failed: \(message)"
        case .exportFailed(let format, let reason):
            return "Failed to export as \(format): \(reason)"

        // General
        case .notImplemented(let feature):
            return "\(feature) is not yet implemented."
        }
    }
}
