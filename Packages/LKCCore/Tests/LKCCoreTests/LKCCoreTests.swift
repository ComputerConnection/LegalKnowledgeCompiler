import XCTest
@testable import LKCCore

final class LKCCoreTests: XCTestCase {

    // MARK: - GraphNode Tests

    func testGraphNodeCreation() {
        let node = GraphNode(
            nodeType: .concept,
            name: "Due Process"
        )

        XCTAssertFalse(node.id.isEmpty)
        XCTAssertEqual(node.nodeType, .concept)
        XCTAssertEqual(node.name, "Due Process")
        XCTAssertNil(node.description)
        XCTAssertNil(node.canonicalName)
        XCTAssertNil(node.sourceDocId)
        XCTAssertNil(node.courseId)
        XCTAssertEqual(node.confidence, 1.0)
        XCTAssertNil(node.metadata)
    }

    func testGraphNodeWithAllFields() {
        let now = Date()
        let node = GraphNode(
            id: "test-id-123",
            nodeType: .case_,
            name: "Marbury v. Madison",
            description: "Landmark Supreme Court case establishing judicial review",
            canonicalName: "marbury_v_madison",
            sourceDocId: "doc-456",
            courseId: "course-789",
            confidence: 0.95,
            metadata: ["year": "1803", "court": "SCOTUS"],
            createdAt: now,
            updatedAt: now
        )

        XCTAssertEqual(node.id, "test-id-123")
        XCTAssertEqual(node.nodeType, .case_)
        XCTAssertEqual(node.name, "Marbury v. Madison")
        XCTAssertEqual(node.description, "Landmark Supreme Court case establishing judicial review")
        XCTAssertEqual(node.canonicalName, "marbury_v_madison")
        XCTAssertEqual(node.sourceDocId, "doc-456")
        XCTAssertEqual(node.courseId, "course-789")
        XCTAssertEqual(node.confidence, 0.95)
        XCTAssertEqual(node.metadata?["year"], "1803")
        XCTAssertEqual(node.metadata?["court"], "SCOTUS")
        XCTAssertEqual(node.createdAt, now)
        XCTAssertEqual(node.updatedAt, now)
    }

    func testGraphNodeIdentifiable() {
        let node1 = GraphNode(id: "same-id", nodeType: .rule, name: "Rule 1")
        let node2 = GraphNode(id: "same-id", nodeType: .rule, name: "Rule 1")
        let node3 = GraphNode(id: "different-id", nodeType: .rule, name: "Rule 1")

        XCTAssertEqual(node1, node2)
        XCTAssertNotEqual(node1, node3)
    }

    func testNodeTypeCaseIterable() {
        let allCases = NodeType.allCases
        XCTAssertEqual(allCases.count, 6)
        XCTAssertTrue(allCases.contains(.concept))
        XCTAssertTrue(allCases.contains(.rule))
        XCTAssertTrue(allCases.contains(.case_))
        XCTAssertTrue(allCases.contains(.course))
        XCTAssertTrue(allCases.contains(.note))
        XCTAssertTrue(allCases.contains(.statute))
    }

    func testNodeTypeRawValues() {
        XCTAssertEqual(NodeType.case_.rawValue, "case")
        XCTAssertEqual(NodeType.concept.rawValue, "concept")
        XCTAssertEqual(NodeType.rule.rawValue, "rule")
    }

    func testGraphNodeCodable() throws {
        let original = GraphNode(
            nodeType: .statute,
            name: "14th Amendment",
            description: "Equal Protection Clause",
            confidence: 0.9
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(original)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(GraphNode.self, from: data)

        XCTAssertEqual(original.id, decoded.id)
        XCTAssertEqual(original.nodeType, decoded.nodeType)
        XCTAssertEqual(original.name, decoded.name)
        XCTAssertEqual(original.description, decoded.description)
        XCTAssertEqual(original.confidence, decoded.confidence)
    }

    // MARK: - EmbeddingVector Tests

    func testEmbeddingVectorDimensions() {
        let vector = EmbeddingVector(values: [1.0, 2.0, 3.0])
        XCTAssertEqual(vector.dimensions, 3)
    }

    func testEmbeddingVectorEmptyDimensions() {
        let vector = EmbeddingVector(values: [])
        XCTAssertEqual(vector.dimensions, 0)
    }

    func testCosineSimilarityIdenticalVectors() {
        let vector = EmbeddingVector(values: [1.0, 2.0, 3.0])
        let similarity = vector.cosineSimilarity(to: vector)
        XCTAssertEqual(similarity, 1.0, accuracy: 1e-6)
    }

    func testCosineSimilarityOrthogonalVectors() {
        let vectorA = EmbeddingVector(values: [1.0, 0.0])
        let vectorB = EmbeddingVector(values: [0.0, 1.0])
        let similarity = vectorA.cosineSimilarity(to: vectorB)
        XCTAssertEqual(similarity, 0.0, accuracy: 1e-6)
    }

    func testCosineSimilarityOppositeVectors() {
        let vectorA = EmbeddingVector(values: [1.0, 0.0])
        let vectorB = EmbeddingVector(values: [-1.0, 0.0])
        let similarity = vectorA.cosineSimilarity(to: vectorB)
        XCTAssertEqual(similarity, -1.0, accuracy: 1e-6)
    }

    func testCosineSimilarityMismatchedDimensions() {
        let vectorA = EmbeddingVector(values: [1.0, 2.0])
        let vectorB = EmbeddingVector(values: [1.0, 2.0, 3.0])
        let similarity = vectorA.cosineSimilarity(to: vectorB)
        XCTAssertEqual(similarity, 0.0)
    }

    func testCosineSimilarityZeroVector() {
        let vectorA = EmbeddingVector(values: [0.0, 0.0, 0.0])
        let vectorB = EmbeddingVector(values: [1.0, 2.0, 3.0])
        let similarity = vectorA.cosineSimilarity(to: vectorB)
        XCTAssertEqual(similarity, 0.0)
    }

    func testCosineSimilarityKnownValue() {
        // cos([1,2,3], [4,5,6]) = (4+10+18) / (sqrt(14) * sqrt(77))
        // = 32 / sqrt(1078) = 32 / 32.8329... ~ 0.9746
        let vectorA = EmbeddingVector(values: [1.0, 2.0, 3.0])
        let vectorB = EmbeddingVector(values: [4.0, 5.0, 6.0])
        let similarity = vectorA.cosineSimilarity(to: vectorB)
        XCTAssertEqual(similarity, 0.9746, accuracy: 0.001)
    }

    func testCosineSimilarityEmptyVectors() {
        let vectorA = EmbeddingVector(values: [])
        let vectorB = EmbeddingVector(values: [])
        let similarity = vectorA.cosineSimilarity(to: vectorB)
        XCTAssertEqual(similarity, 0.0)
    }

    // MARK: - GraphEdge Tests

    func testGraphEdgeCreation() {
        let edge = GraphEdge(
            sourceNodeId: "node-1",
            targetNodeId: "node-2",
            edgeType: .establishes
        )

        XCTAssertFalse(edge.id.isEmpty)
        XCTAssertEqual(edge.sourceNodeId, "node-1")
        XCTAssertEqual(edge.targetNodeId, "node-2")
        XCTAssertEqual(edge.edgeType, .establishes)
        XCTAssertEqual(edge.weight, 1.0)
        XCTAssertEqual(edge.confidence, 1.0)
    }

    func testEdgeTypeRawValues() {
        XCTAssertEqual(EdgeType.belongsTo.rawValue, "belongs_to")
        XCTAssertEqual(EdgeType.relatesTo.rawValue, "relates_to")
        XCTAssertEqual(EdgeType.establishes.rawValue, "establishes")
    }

    // MARK: - Course Tests

    func testCourseCreation() {
        let course = Course(
            name: "Constitutional Law",
            professor: "Prof. Smith",
            semester: "Fall 2025",
            color: "#FF5733"
        )

        XCTAssertFalse(course.id.isEmpty)
        XCTAssertEqual(course.name, "Constitutional Law")
        XCTAssertEqual(course.professor, "Prof. Smith")
        XCTAssertEqual(course.semester, "Fall 2025")
        XCTAssertEqual(course.color, "#FF5733")
    }

    // MARK: - LKCError Tests

    func testLKCErrorDescriptions() {
        let error1 = LKCError.nodeNotFound(id: "abc")
        XCTAssertNotNil(error1.errorDescription)
        XCTAssertTrue(error1.errorDescription!.contains("abc"))

        let error2 = LKCError.apiKeyMissing
        XCTAssertNotNil(error2.errorDescription)
        XCTAssertTrue(error2.errorDescription!.contains("API key"))

        let error3 = LKCError.rateLimited(retryAfter: 30)
        XCTAssertNotNil(error3.errorDescription)
        XCTAssertTrue(error3.errorDescription!.contains("30"))

        let error4 = LKCError.rateLimited(retryAfter: nil)
        XCTAssertNotNil(error4.errorDescription)
        XCTAssertTrue(error4.errorDescription!.contains("try again"))
    }

    // MARK: - SearchResult Tests

    func testSearchResultCreation() {
        let result = SearchResult(
            nodeId: "node-1",
            documentId: "doc-1",
            title: "Due Process",
            excerpt: "The concept of due process...",
            score: 0.85,
            source: .hybrid
        )

        XCTAssertFalse(result.id.isEmpty)
        XCTAssertEqual(result.nodeId, "node-1")
        XCTAssertEqual(result.documentId, "doc-1")
        XCTAssertEqual(result.title, "Due Process")
        XCTAssertEqual(result.score, 0.85)
        XCTAssertEqual(result.source, .hybrid)
    }
}
