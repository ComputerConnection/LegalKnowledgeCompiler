import Foundation
import LKCCore
import LKCDB

/// Exports an outline as a Microsoft Word (.docx) document.
///
/// This exporter is currently a stub. A future implementation will use
/// the OOXML format to generate a proper Word document with styled headings
/// and paragraph content.
public struct DocxExporter: Sendable {

    public init() {}

    /// Exports an outline to a DOCX file.
    ///
    /// - Parameters:
    ///   - outlineId: The ID of the outline to export.
    ///   - db: The database actor for reading outline sections.
    /// - Returns: A file URL pointing to the exported DOCX file.
    /// - Throws: ``LKCError/notImplemented(feature:)`` (stub implementation).
    public func export(outlineId: String, db: DatabaseActor) async throws -> URL {
        throw LKCError.notImplemented(feature: "DOCX export")
    }
}
