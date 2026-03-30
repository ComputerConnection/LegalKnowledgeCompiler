import Foundation
import CryptoKit

// MARK: - DuplicateDetector

/// Provides SHA-256 hashing utilities for detecting duplicate documents during ingestion.
///
/// The ``IngestionPipeline`` uses `DuplicateDetector.hash(text:)` to compute a content
/// hash before inserting a new document. If a document with the same hash already exists,
/// the ingestion is skipped and a ``LKCError/duplicateDocument(hash:)`` error is reported.
///
/// ## Hash Stability
/// The hash is computed over the raw UTF-8 bytes of the text. Any difference in whitespace,
/// encoding, or content will produce a different hash. This means that re-parsing the same
/// file should always produce the same hash, but reformatting a document may not.
public struct DuplicateDetector: Sendable {

    /// Computes a SHA-256 hash of the given text content.
    ///
    /// - Parameter text: The text content to hash.
    /// - Returns: A lowercase hexadecimal string representation of the SHA-256 digest.
    public static func hash(text: String) -> String {
        let data = Data(text.utf8)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Computes a SHA-256 hash of a file's raw bytes.
    ///
    /// Unlike ``hash(text:)``, this method hashes the raw file data without
    /// interpreting it as text. This is useful for binary file formats.
    ///
    /// - Parameter fileURL: The URL of the file to hash.
    /// - Returns: A lowercase hexadecimal string representation of the SHA-256 digest.
    /// - Throws: An error if the file cannot be read.
    public static func hash(fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
