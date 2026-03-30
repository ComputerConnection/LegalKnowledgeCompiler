import Foundation
import LKCCore

// MARK: - ProviderFactory

/// Factory for creating ``CloudProvider`` instances by provider name.
///
/// Centralizes provider construction so that callers do not need to know
/// concrete provider types. New providers can be added by extending the
/// `switch` statement in ``create(provider:apiKey:model:)``.
///
/// Usage:
/// ```swift
/// let provider = ProviderFactory.create(
///     provider: "anthropic",
///     apiKey: apiKey,
///     model: "claude-sonnet-4-20250514"
/// )
/// let response = try await provider.generate(...)
/// ```
public struct ProviderFactory: Sendable {

    // MARK: - Factory Method

    /// Creates a ``CloudProvider`` for the specified provider name.
    ///
    /// - Parameters:
    ///   - provider: The provider identifier. Accepted values:
    ///     - `"anthropic"` or `"claude"` for the Anthropic Claude API.
    ///   - apiKey: The API key for authentication.
    ///   - model: An optional model identifier override. When `nil`, each provider
    ///            uses its own default model.
    /// - Returns: A configured ``CloudProvider`` instance.
    /// - Note: Calling with an unrecognized provider name causes a fatal error.
    ///         In a future version this may return an optional or throw instead.
    public static func create(
        provider: String,
        apiKey: String,
        model: String? = nil
    ) -> any CloudProvider {
        switch provider.lowercased() {
        case "anthropic", "claude":
            return ClaudeProvider(apiKey: apiKey, model: model ?? "claude-sonnet-4-20250514")
        default:
            fatalError("Unknown provider: \(provider). Supported providers: anthropic, claude.")
        }
    }
}
