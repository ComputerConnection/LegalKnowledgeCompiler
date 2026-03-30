import Foundation
import LKCCore
import LKCDB

/// Exports an outline as a PDF document.
///
/// This exporter is currently a stub. A future implementation will use
/// Core Graphics or a similar framework to render a properly formatted
/// PDF with headings, body text, and citation footnotes.
public struct PDFExporter: Sendable {

    public init() {}

    /// Exports an outline to a PDF file.
    ///
    /// - Parameters:
    ///   - outlineId: The ID of the outline to export.
    ///   - db: The database actor for reading outline sections.
    /// - Returns: A file URL pointing to the exported PDF file.
    /// - Throws: ``LKCError/notImplemented(feature:)`` (stub implementation).
    public func export(outlineId: String, db: DatabaseActor) async throws -> URL {
        throw LKCError.notImplemented(feature: "PDF export")
    }
}
