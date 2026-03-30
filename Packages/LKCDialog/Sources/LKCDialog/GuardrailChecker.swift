import Foundation
import LKCCore

/// Validates inputs and outputs against academic integrity guardrails.
///
/// The Socratic method is the core pedagogical approach of LKC. `GuardrailChecker`
/// enforces this by rejecting requests that appear to ask for complete work (essays,
/// briefs, homework answers) and warning when responses are suspiciously long, which
/// may indicate the model has drifted from guided questioning into direct answering.
public struct GuardrailChecker: Sendable {

    // MARK: - Prohibited Patterns

    /// Phrases that suggest the student is asking for complete work rather than
    /// Socratic guidance.
    private static let prohibitedInputPatterns = [
        "write me an essay",
        "write a complete",
        "do my homework",
        "write my brief",
        "complete this assignment",
    ]

    /// The word-count threshold above which an output triggers a warning.
    private static let outputWordCountWarningThreshold = 1500

    // MARK: - Validation

    /// Validates a student question against academic-integrity guardrails.
    ///
    /// Scans the lowercased question for prohibited patterns that suggest the student
    /// is requesting complete work rather than Socratic guidance.
    ///
    /// - Parameter question: The student's input text.
    /// - Throws: ``LKCError/providerError(provider:message:)`` if a prohibited pattern
    ///   is detected, with a message explaining the Socratic method expectation.
    public static func validateInput(question: String) throws {
        let lowered = question.lowercased()
        for pattern in prohibitedInputPatterns {
            if lowered.contains(pattern) {
                throw LKCError.providerError(
                    provider: "guardrail",
                    message: "This request appears to ask for complete work. "
                        + "LKC uses the Socratic method to help you learn, not to do "
                        + "your work for you. Try rephrasing as a question about the concept."
                )
            }
        }
    }

    /// Validates a model response against output guardrails.
    ///
    /// Currently checks if the response exceeds the word-count warning threshold,
    /// which may indicate the model has generated a full essay rather than using
    /// the Socratic method. Logs a warning but does not block the response, as
    /// some legitimate responses may be lengthy.
    ///
    /// - Parameter response: The full response text from the cloud provider.
    /// - Throws: Currently does not throw, but the signature allows for future
    ///   blocking guardrails to be added.
    public static func validateOutput(response: String) throws {
        let wordCount = response.split(separator: " ").count
        if wordCount > outputWordCountWarningThreshold {
            print(
                "[GuardrailChecker] Warning: Response is \(wordCount) words, "
                    + "which may exceed Socratic guidelines"
            )
        }
    }
}
