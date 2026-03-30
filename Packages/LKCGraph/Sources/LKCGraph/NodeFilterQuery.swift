import Foundation
import LKCCore
import LKCDB
import GRDB

// MARK: - NodeRepository Filter Extension

/// Extends ``NodeRepository`` with a `find(in:filter:)` method that supports
/// the multi-criteria ``NodeFilter`` type.
///
/// This extension lives in the LKCGraph package because ``NodeFilter`` queries
/// may involve joins across multiple tables and the filtering logic is a
/// graph-level concern.
extension NodeRepository {

    /// Finds all graph nodes matching the given filter criteria.
    ///
    /// The filter supports combining multiple criteria:
    /// - `courseIds`: restrict to nodes belonging to specific courses.
    /// - `nodeTypes`: restrict to specific node types (concept, rule, case, etc.).
    /// - `dateRange`: restrict to nodes created within a date range.
    /// - `minConfidence`: restrict to nodes with confidence >= threshold.
    /// - `searchText`: perform a FTS5 full-text search on node name and description.
    ///
    /// When `searchText` is provided, the query joins against the `nodes_fts` virtual table.
    /// All other criteria are combined with AND logic.
    ///
    /// - Parameters:
    ///   - db: An open database connection.
    ///   - filter: The ``NodeFilter`` specifying the criteria.
    /// - Returns: An array of matching ``GraphNode`` values.
    public func find(in db: Database, filter: NodeFilter) throws -> [GraphNode] {
        var conditions: [String] = []
        var arguments: [any DatabaseValueConvertible] = []

        let iso8601Formatter: ISO8601DateFormatter = {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return formatter
        }()

        // Course filter
        if let courseIds = filter.courseIds, !courseIds.isEmpty {
            let placeholders = courseIds.map { _ in "?" }.joined(separator: ", ")
            conditions.append("n.course_id IN (\(placeholders))")
            arguments.append(contentsOf: courseIds)
        }

        // Node type filter
        if let nodeTypes = filter.nodeTypes, !nodeTypes.isEmpty {
            let placeholders = nodeTypes.map { _ in "?" }.joined(separator: ", ")
            conditions.append("n.node_type IN (\(placeholders))")
            arguments.append(contentsOf: nodeTypes.map(\.rawValue))
        }

        // Date range filter
        if let dateRange = filter.dateRange {
            conditions.append("n.created_at >= ?")
            arguments.append(iso8601Formatter.string(from: dateRange.lowerBound))
            conditions.append("n.created_at <= ?")
            arguments.append(iso8601Formatter.string(from: dateRange.upperBound))
        }

        // Confidence filter
        if let minConfidence = filter.minConfidence {
            conditions.append("n.confidence >= ?")
            arguments.append(minConfidence)
        }

        // Full-text search filter
        var usesFTS = false
        if let searchText = filter.searchText, !searchText.isEmpty {
            usesFTS = true
            conditions.append("nodes_fts MATCH ?")
            arguments.append(searchText)
        }

        // Build the SQL query
        var sql: String
        if usesFTS {
            sql = """
                SELECT n.*
                FROM graph_nodes n
                JOIN nodes_fts fts ON n.rowid = fts.rowid
                """
        } else {
            sql = "SELECT n.* FROM graph_nodes n"
        }

        if !conditions.isEmpty {
            sql += " WHERE " + conditions.joined(separator: " AND ")
        }

        if usesFTS {
            sql += " ORDER BY rank"
        } else {
            sql += " ORDER BY n.updated_at DESC"
        }

        let rows = try Row.fetchAll(db, sql: sql, arguments: StatementArguments(arguments))
        return rows.map(NodeRepository.nodeFromRow)
    }
}
