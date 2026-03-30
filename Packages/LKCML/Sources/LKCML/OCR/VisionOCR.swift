import Foundation
#if canImport(Vision)
import Vision
#endif
import LKCCore

// MARK: - VisionOCR

/// Performs optical character recognition on images using Apple's Vision framework.
///
/// Wraps `VNRecognizeTextRequest` to extract text from scanned document images,
/// photos of textbook pages, and other image-based legal materials.
///
/// Requires the Vision framework, which is available on macOS 10.15+.
public struct VisionOCR: Sendable {

    // MARK: - Initialization

    public init() {}

    // MARK: - Text Recognition

    /// Recognizes and extracts text from an image at the given URL.
    ///
    /// - Parameter imageURL: A file URL pointing to the image to process.
    ///   Supported formats include PNG, JPEG, TIFF, and HEIC.
    /// - Returns: The recognized text content as a single string with newline
    ///   separators between recognized text blocks.
    /// - Throws: ``LKCError/notImplemented(feature:)`` in the current stub,
    ///   or ``LKCError/inferenceError(_:)`` if the Vision request fails.
    public func recognizeText(in imageURL: URL) async throws -> String {
        #if canImport(Vision)
        return try await withCheckedThrowingContinuation { continuation in
            guard let imageSource = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
                continuation.resume(throwing: LKCError.inferenceError(
                    "Failed to load image from \(imageURL.lastPathComponent)"
                ))
                return
            }

            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    continuation.resume(throwing: LKCError.inferenceError(
                        "Vision OCR failed: \(error.localizedDescription)"
                    ))
                    return
                }

                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: "")
                    return
                }

                let recognizedStrings = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                }

                let fullText = recognizedStrings.joined(separator: "\n")
                continuation.resume(returning: fullText)
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: LKCError.inferenceError(
                    "Vision request handler failed: \(error.localizedDescription)"
                ))
            }
        }
        #else
        throw LKCError.notImplemented(feature: "Vision OCR (not available on this platform)")
        #endif
    }
}
