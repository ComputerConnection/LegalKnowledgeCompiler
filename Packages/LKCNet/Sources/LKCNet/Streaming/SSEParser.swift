import Foundation

// MARK: - SSEParser

/// Parses individual lines from a Server-Sent Events (SSE) stream.
///
/// SSE is the standard streaming format used by the Anthropic Messages API.
/// Each event consists of one or more field lines (`event:`, `data:`, `id:`)
/// followed by a blank line. This parser processes lines one at a time and
/// accumulates fields until a complete event is ready.
///
/// Usage:
/// ```swift
/// let parser = SSEParser()
/// for line in incomingLines {
///     if let event = parser.parse(line: line) {
///         // Process the complete event
///     }
/// }
/// ```
public struct SSEParser: Sendable {

    // MARK: - SSEEvent

    /// A single parsed Server-Sent Event.
    public struct SSEEvent: Sendable {
        /// The event type (from the `event:` field), or `nil` for unnamed events.
        public let event: String?

        /// The event data (from the `data:` field). Multiple `data:` lines are
        /// concatenated with newline separators.
        public let data: String

        /// The event ID (from the `id:` field), or `nil` if not present.
        public let id: String?

        public init(event: String?, data: String, id: String? = nil) {
            self.event = event
            self.data = data
            self.id = id
        }
    }

    // MARK: - State

    private var currentEvent: String?
    private var currentData: [String] = []
    private var currentId: String?

    // MARK: - Initialization

    public init() {}

    // MARK: - Parsing

    /// Processes a single line from the SSE stream.
    ///
    /// Call this method for each line received from the stream. An ``SSEEvent``
    /// is returned when a blank line is encountered (signaling the end of an event)
    /// and accumulated data fields are present.
    ///
    /// - Parameter line: A single line from the SSE stream (without trailing newline).
    /// - Returns: A completed ``SSEEvent`` if the line terminates an event, or `nil`
    ///            if more lines are needed.
    public mutating func parse(line: String) -> SSEEvent? {
        // A blank line signals the dispatch of the accumulated event.
        if line.isEmpty {
            guard !currentData.isEmpty else {
                // No data accumulated; ignore the blank line.
                return nil
            }

            let event = SSEEvent(
                event: currentEvent,
                data: currentData.joined(separator: "\n"),
                id: currentId
            )

            // Reset accumulated state for the next event.
            currentEvent = nil
            currentData = []
            currentId = nil

            return event
        }

        // Ignore SSE comments (lines starting with ":").
        if line.hasPrefix(":") {
            return nil
        }

        // Parse "field: value" pairs.
        let field: String
        let value: String

        if let colonIndex = line.firstIndex(of: ":") {
            field = String(line[line.startIndex..<colonIndex])
            let afterColon = line.index(after: colonIndex)
            if afterColon < line.endIndex && line[afterColon] == " " {
                value = String(line[line.index(after: afterColon)...])
            } else {
                value = String(line[afterColon...])
            }
        } else {
            // A line with no colon is treated as a field name with an empty value.
            field = line
            value = ""
        }

        switch field {
        case "event":
            currentEvent = value
        case "data":
            currentData.append(value)
        case "id":
            currentId = value
        case "retry":
            // Retry intervals are not used by this client; ignored.
            break
        default:
            // Unknown fields are ignored per the SSE specification.
            break
        }

        return nil
    }
}
