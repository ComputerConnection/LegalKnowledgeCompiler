import Foundation
import LKCCore

// MARK: - CloudAPIClient

/// A general-purpose HTTP client for communicating with cloud AI provider APIs.
///
/// Built on `URLSession`, this client handles JSON request/response cycles and
/// Server-Sent Events (SSE) streaming. It injects common headers such as
/// `Content-Type`, API key authentication, and API versioning.
///
/// Thread-safe by design: `URLSession` is inherently thread-safe, the base URL
/// and API key are immutable, and no mutable state is held.
public final class CloudAPIClient: Sendable {

    // MARK: - Properties

    private let session: URLSession
    private let baseURL: URL
    private let apiKey: String

    // MARK: - Initialization

    /// Creates a new API client.
    ///
    /// - Parameters:
    ///   - baseURL: The root URL of the API (e.g. `https://api.anthropic.com`).
    ///   - apiKey: The authentication key sent in every request.
    public init(baseURL: URL, apiKey: String) {
        self.baseURL = baseURL
        self.apiKey = apiKey

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: config)
    }

    // MARK: - Standard POST

    /// Sends a POST request and returns the response body.
    ///
    /// - Parameters:
    ///   - path: The API path appended to the base URL (e.g. "/v1/messages").
    ///   - body: The JSON-encoded request body.
    ///   - headers: Additional HTTP headers to include.
    /// - Returns: The raw response body data.
    /// - Throws: ``LKCError/networkError(_:)`` for connection failures,
    ///           ``LKCError/rateLimited(retryAfter:)`` on HTTP 429,
    ///           ``LKCError/providerError(provider:message:)`` for other HTTP errors.
    public func post(
        path: String,
        body: Data,
        headers: [String: String] = [:]
    ) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LKCError.networkError("Request failed: \(error.localizedDescription)")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw LKCError.networkError("Invalid response type")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            if httpResponse.statusCode == 429 {
                let retryAfter = httpResponse.value(forHTTPHeaderField: "retry-after")
                    .flatMap { TimeInterval($0) }
                throw LKCError.rateLimited(retryAfter: retryAfter)
            }
            let bodyString = String(data: data, encoding: .utf8) ?? "unknown"
            throw LKCError.providerError(
                provider: "claude",
                message: "HTTP \(httpResponse.statusCode): \(bodyString)"
            )
        }

        return data
    }

    // MARK: - Streaming POST

    /// Sends a POST request and returns an async stream of SSE data chunks.
    ///
    /// Each yielded `Data` value corresponds to the JSON payload of a single
    /// `data:` line in the SSE stream. The `event:` and `id:` fields are not
    /// forwarded; consumers should parse the JSON to determine event type.
    ///
    /// - Parameters:
    ///   - path: The API path appended to the base URL.
    ///   - body: The JSON-encoded request body (should include `"stream": true`).
    ///   - headers: Additional HTTP headers to include.
    /// - Returns: An ``AsyncThrowingStream`` of raw JSON `Data` chunks.
    public func streamPost(
        path: String,
        body: Data,
        headers: [String: String] = [:]
    ) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    var request = URLRequest(url: baseURL.appendingPathComponent(path))
                    request.httpMethod = "POST"
                    request.httpBody = body
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                    request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

                    for (key, value) in headers {
                        request.setValue(value, forHTTPHeaderField: key)
                    }

                    let (bytes, response) = try await session.bytes(for: request)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw LKCError.networkError("Invalid response type for stream")
                    }

                    guard (200...299).contains(httpResponse.statusCode) else {
                        if httpResponse.statusCode == 429 {
                            let retryAfter = httpResponse.value(forHTTPHeaderField: "retry-after")
                                .flatMap { TimeInterval($0) }
                            throw LKCError.rateLimited(retryAfter: retryAfter)
                        }
                        throw LKCError.networkError(
                            "Stream request failed with HTTP \(httpResponse.statusCode)"
                        )
                    }

                    for try await line in bytes.lines {
                        if line.hasPrefix("data: ") {
                            let jsonString = String(line.dropFirst(6))
                            if jsonString == "[DONE]" {
                                break
                            }
                            if let data = jsonString.data(using: .utf8) {
                                continuation.yield(data)
                            }
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
}
