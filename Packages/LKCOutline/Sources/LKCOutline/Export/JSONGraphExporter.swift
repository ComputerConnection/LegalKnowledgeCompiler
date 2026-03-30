import Foundation
import LKCCore
import LKCDB
import LKCGraph

/// Exports the knowledge graph (or a course subgraph) as a JSON file.
///
/// The JSON output contains the serialized array of ``GraphNode`` values.
/// The file is written to the `LegalKnowledgeCompiler/exports` directory
/// inside Application Support.
public struct JSONGraphExporter: Sendable {

    public init() {}

    /// Exports an outline's associated graph data as JSON.
    ///
    /// - Parameters:
    ///   - outlineId: The ID of the outline to export graph data for.
    ///   - db: The database actor for reading data.
    /// - Returns: A file URL pointing to the exported JSON file.
    /// - Throws: ``LKCError/notImplemented(feature:)`` (stub implementation).
    public func export(outlineId: String, db: DatabaseActor) async throws -> URL {
        throw LKCError.notImplemented(feature: "JSON graph export from outline")
    }

    /// Exports the entire knowledge graph or a course subgraph as JSON.
    ///
    /// If a `courseId` is provided, only that course's subgraph is exported.
    /// Otherwise, an empty graph subset is exported as a placeholder.
    ///
    /// - Parameters:
    ///   - courseId: A course ID to export a subgraph for, or `nil` for the full graph.
    ///   - db: The database actor (currently unused but reserved for future use).
    ///   - graphEngine: The graph engine for retrieving subgraph data.
    /// - Returns: A file URL pointing to the exported JSON file.
    public func exportGraph(
        courseId: String?,
        db: DatabaseActor,
        graphEngine: GraphEngine
    ) async throws -> URL {
        let subgraph: GraphSubset
        if let courseId = courseId {
            subgraph = try await graphEngine.courseSubgraph(courseId: courseId)
        } else {
            // Full graph export - stub returns empty subset
            subgraph = GraphSubset(nodes: [], edges: [])
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(subgraph.nodes)

        let exportDir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("LegalKnowledgeCompiler/exports")
        try FileManager.default.createDirectory(
            at: exportDir,
            withIntermediateDirectories: true
        )
        let fileURL = exportDir.appendingPathComponent("graph-export.json")
        try data.write(to: fileURL)
        return fileURL
    }
}
