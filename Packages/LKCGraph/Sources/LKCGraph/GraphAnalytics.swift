import Foundation
import LKCCore
import LKCDB
import GRDB

// MARK: - CoverageReport

/// A report on how many nodes of a particular type exist for a course and their
/// average confidence level.
///
/// Used by ``GraphAnalytics/coverageDensity(courseId:)`` to provide an overview
/// of knowledge coverage for a course.
public struct CoverageReport: Sendable {
    /// The node type this report covers.
    public let nodeType: NodeType
    /// The number of nodes of this type in the course.
    public let count: Int
    /// The average confidence across all nodes of this type.
    public let avgConfidence: Double

    public init(nodeType: NodeType, count: Int, avgConfidence: Double) {
        self.nodeType = nodeType
        self.count = count
        self.avgConfidence = avgConfidence
    }
}

// MARK: - CrossCourseLink

/// Represents a node that is connected to nodes in other courses, indicating
/// cross-course conceptual overlap.
///
/// Used by ``GraphAnalytics/crossCourseConnections(nodeId:)`` to identify
/// how a concept bridges across multiple courses.
public struct CrossCourseLink: Sendable {
    /// The node that has cross-course connections.
    public let node: GraphNode
    /// The IDs of courses that this node is connected to (excluding its own course).
    public let linkedCourseIds: [String]
    /// The total number of edges connecting this node to nodes in other courses.
    public let edgeCount: Int

    public init(node: GraphNode, linkedCourseIds: [String], edgeCount: Int) {
        self.node = node
        self.linkedCourseIds = linkedCourseIds
        self.edgeCount = edgeCount
    }
}

// MARK: - GraphAnalytics

/// Provides analytical queries over the knowledge graph, including coverage density
/// and cross-course connection discovery.
///
/// All methods are `async` and delegate database access to the ``DatabaseActor``.
public struct GraphAnalytics: Sendable {
    private let db: DatabaseActor

    /// Creates a new analytics instance.
    ///
    /// - Parameter db: The database actor for reading graph data.
    public init(db: DatabaseActor) {
        self.db = db
    }

    /// Computes coverage density for a course, reporting how many nodes of each type
    /// exist and their average confidence.
    ///
    /// This is useful for identifying gaps in knowledge extraction -- for example,
    /// a course with many `concept` nodes but few `case_` nodes may need more
    /// case briefs ingested.
    ///
    /// - Parameter courseId: The course ID to analyze.
    /// - Returns: An array of ``CoverageReport`` values, one per node type that has
    ///   at least one node in the course.
    public func coverageDensity(courseId: String) async throws -> [CoverageReport] {
        try await db.read { database in
            let rows = try Row.fetchAll(database, sql: """
                SELECT node_type, COUNT(*) as count, AVG(confidence) as avg_confidence
                FROM graph_nodes
                WHERE course_id = ?
                GROUP BY node_type
                ORDER BY count DESC
                """,
                arguments: [courseId]
            )

            return rows.compactMap { row -> CoverageReport? in
                guard let rawType: String = row["node_type"],
                      let nodeType = NodeType(rawValue: rawType) else {
                    return nil
                }
                let count: Int = row["count"] ?? 0
                let avgConfidence: Double = row["avg_confidence"] ?? 0.0
                return CoverageReport(nodeType: nodeType, count: count, avgConfidence: avgConfidence)
            }
        }
    }

    /// Finds cross-course connections for a given node.
    ///
    /// For the specified node, this method examines all edges (both outgoing and incoming)
    /// and identifies connected nodes that belong to different courses. Each unique
    /// cross-course connection is reported as a ``CrossCourseLink``.
    ///
    /// - Parameter nodeId: The node ID to find cross-course connections for.
    /// - Returns: An array of ``CrossCourseLink`` values. Returns an empty array if the
    ///   node has no cross-course connections.
    /// - Throws: ``LKCError/nodeNotFound(id:)`` if the node does not exist.
    public func crossCourseConnections(nodeId: String) async throws -> [CrossCourseLink] {
        try await db.read { database in
            let nodeRepo = NodeRepository()
            let edgeRepo = EdgeRepository()

            guard let sourceNode = try nodeRepo.get(in: database, id: nodeId) else {
                throw LKCError.nodeNotFound(id: nodeId)
            }

            let sourceCourseId = sourceNode.courseId

            // Collect all connected node IDs
            let outgoing = try edgeRepo.findFromNode(in: database, nodeId: nodeId)
            let incoming = try edgeRepo.findToNode(in: database, nodeId: nodeId)

            var connectedNodeIds: Set<String> = []
            for edge in outgoing {
                connectedNodeIds.insert(edge.targetNodeId)
            }
            for edge in incoming {
                connectedNodeIds.insert(edge.sourceNodeId)
            }

            // Group connected nodes by course (excluding the source node's course)
            var courseNodeMap: [String: [GraphNode]] = [:]
            var crossCourseEdgeCount: [String: Int] = [:]

            for connectedId in connectedNodeIds {
                guard let connectedNode = try nodeRepo.get(in: database, id: connectedId) else { continue }
                guard let connectedCourseId = connectedNode.courseId else { continue }

                // Only include nodes from different courses
                if connectedCourseId != sourceCourseId {
                    courseNodeMap[connectedCourseId, default: []].append(connectedNode)

                    // Count edges to this course
                    let edgesToNode = outgoing.filter { $0.targetNodeId == connectedId }.count
                        + incoming.filter { $0.sourceNodeId == connectedId }.count
                    crossCourseEdgeCount[connectedCourseId, default: 0] += edgesToNode
                }
            }

            // Build results
            if courseNodeMap.isEmpty {
                return []
            }

            let linkedCourseIds = Array(courseNodeMap.keys.sorted())
            let totalEdgeCount = crossCourseEdgeCount.values.reduce(0, +)

            return [CrossCourseLink(
                node: sourceNode,
                linkedCourseIds: linkedCourseIds,
                edgeCount: totalEdgeCount
            )]
        }
    }
}
