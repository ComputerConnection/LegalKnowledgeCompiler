import XCTest
@testable import LKCIngest
@testable import LKCCore
@testable import LKCDB
@testable import LKCML
@testable import LKCGraph

final class IngestionPipelineTests: XCTestCase {

    private var db: DatabaseActor!
    private var mlx: MLXActor!
    private var graphEngine: GraphEngine!
    private var pipeline: IngestionPipeline!

    override func setUp() async throws {
        db = try DatabaseActor(inMemory: true)
        mlx = MLXActor()
        graphEngine = GraphEngine(db: db, embeddingProvider: EmbeddingGenerator())
        pipeline = IngestionPipeline(db: db, mlx: mlx, graphEngine: graphEngine)
    }

    // MARK: - Entity Extraction (regex-based)

    func testEntityExtractionFromTortsNotes() async throws {
        let text = """
        The landmark case Palsgraf v. Long Island Railroad Co. (1928) established the
        foreseeability test for determining duty. The Learned Hand formula from
        United States v. Carroll Towing Co. (1947) provides an economic framework.
        See Byrne v. Boadle (1863). Under § 402A of the Restatement, strict liability
        applies. The Due Process Clause of the Fourteenth Amendment limits punitive damages.
        The doctrine of res ipsa loquitur allows an inference of negligence. The
        principle of foreseeability from Palsgraf applies here. The standard of care
        varies by context. See also Anderson v. Minneapolis Railway Co.
        """

        let entities = try await mlx.extractEntities(text: text)

        // Case citations
        let cases = entities.filter { $0.entityType == .case_ }
        let caseNames = cases.map { $0.text }
        XCTAssertTrue(caseNames.contains(where: { $0.contains("Palsgraf") }), "Should find Palsgraf")
        XCTAssertTrue(caseNames.contains(where: { $0.contains("Carroll Towing") }), "Should find Carroll Towing")
        XCTAssertTrue(caseNames.contains(where: { $0.contains("Byrne") }), "Should find Byrne v. Boadle")

        // Legal doctrines/concepts
        let concepts = entities.filter { $0.entityType == .concept }
        let conceptNames = concepts.map { $0.text.lowercased() }
        XCTAssertTrue(conceptNames.contains(where: { $0.contains("res ipsa loquitur") }),
                      "Should find doctrine of res ipsa loquitur")
        XCTAssertTrue(conceptNames.contains(where: { $0.contains("foreseeability") }),
                      "Should find principle of foreseeability")

        // Constitutional provisions
        let constitutionalEntities = entities.filter {
            $0.text.contains("Amendment") || $0.text.contains("Clause")
        }
        XCTAssertTrue(constitutionalEntities.contains(where: { $0.text.contains("Due Process Clause") }),
                      "Should find Due Process Clause")
        XCTAssertTrue(constitutionalEntities.contains(where: { $0.text.contains("Fourteenth Amendment") }),
                      "Should find Fourteenth Amendment")

        // Statute references
        let statutes = entities.filter { $0.entityType == .statute }
        XCTAssertTrue(statutes.contains(where: { $0.text.contains("402") }),
                      "Should find § 402A")

        // All entities should have regex source metadata
        for entity in entities {
            XCTAssertEqual(entity.metadata["source"], "regex")
            XCTAssertGreaterThan(entity.confidence, 0)
        }

        // Deduplication check — Palsgraf appears twice in text but should be extracted once
        let palsgrafCount = entities.filter { $0.text.lowercased().contains("palsgraf") }.count
        XCTAssertEqual(palsgrafCount, 1, "Deduplication should merge repeated Palsgraf references")
    }

    func testEntityExtractionFromContractsBrief() async throws {
        let text = """
        CASE BRIEF: Hadley v. Baxendale (1854)
        Court: Court of Exchequer, England
        FACTS: Hadley operated a mill. The doctrine of contemplation of the parties
        applies. Related: Hicks v. Baines, Victoria Laundry v. Newman Industries (1949),
        Koufos v. Czarnikow (1969). The rule of foreseeability in contract damages.
        The principle of efficient breach. The rule of mitigation. The Due Process
        Clause limits on punitive damages.
        """

        let entities = try await mlx.extractEntities(text: text)

        let cases = entities.filter { $0.entityType == .case_ }
        let caseNames = cases.map { $0.text }
        XCTAssertTrue(caseNames.contains(where: { $0.contains("Hadley") && $0.contains("Baxendale") }),
                      "Should find Hadley v. Baxendale")
        XCTAssertTrue(caseNames.contains(where: { $0.contains("Victoria Laundry") }),
                      "Should find Victoria Laundry v. Newman Industries")

        let concepts = entities.filter { $0.entityType == .concept }
        let conceptNames = concepts.map { $0.text.lowercased() }
        XCTAssertTrue(conceptNames.contains(where: { $0.contains("contemplation") }),
                      "Should find doctrine of contemplation")
        XCTAssertTrue(conceptNames.contains(where: { $0.contains("efficient breach") }),
                      "Should find principle of efficient breach")
        XCTAssertTrue(conceptNames.contains(where: { $0.contains("mitigation") }),
                      "Should find rule of mitigation")
    }

    // MARK: - Heuristic Document Classification

    func testHeuristicClassification() async throws {
        let caseBriefText = "CASE BRIEF: Hadley v. Baxendale\nFACTS: The plaintiff operated..."
        let classNotesText = "# Torts I — Class Notes — Week 3\n## Negligence: Duty and Breach"
        let outlineText = "OUTLINE\nTable of Contents\nI. Negligence\nII. Strict Liability"
        let syllabusText = "SYLLABUS\nOffice Hours: Mon 2-4pm\nGrading: 100% final exam"

        let briefType = try await mlx.classifyDocument(text: caseBriefText)
        XCTAssertEqual(briefType, .caseBrief, "Should classify as caseBrief")

        let notesType = try await mlx.classifyDocument(text: classNotesText)
        XCTAssertEqual(notesType, .classNotes, "Should classify as classNotes")

        let outlineType = try await mlx.classifyDocument(text: outlineText)
        XCTAssertEqual(outlineType, .outline, "Should classify as outline")

        let syllabusType = try await mlx.classifyDocument(text: syllabusText)
        XCTAssertEqual(syllabusType, .syllabus, "Should classify as syllabus")
    }

    // MARK: - Full Pipeline Integration

    func testFullPipelineWithPlainText() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LKCTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let content = """
        CASE BRIEF: Hadley v. Baxendale (1854)
        Court: Court of Exchequer, England
        Citation: 9 Exch. 341

        FACTS:
        Hadley operated a mill in Gloucester. The mill's crankshaft broke.
        Hadley hired Baxendale's carrier service.

        HOLDING:
        Damages for breach of contract are limited to those that either:
        1. Arise naturally from the breach, OR
        2. Were reasonably contemplated by both parties

        RULE:
        The rule of foreseeability in contract damages. A breaching party is only
        liable for damages that were foreseeable. This is the doctrine of contemplation
        of the parties.

        RELATED CASES:
        Victoria Laundry v. Newman Industries (1949)
        Koufos v. Czarnikow (1969)

        RELATED CONCEPTS:
        - doctrine of expectation damages
        - principle of efficient breach
        - rule of mitigation
        """
        let contractsFile = tempDir.appendingPathComponent("contracts-brief.txt")
        try content.write(to: contractsFile, atomically: true, encoding: .utf8)

        // Track events
        var events: [IngestionEvent] = []

        let result = try await pipeline.ingest(files: [contractsFile]) { event in
            events.append(event)
        }

        // Pipeline result assertions
        XCTAssertEqual(result.documentsProcessed, 1)
        XCTAssertEqual(result.documentsFailed, 0)
        XCTAssertGreaterThan(result.nodesCreated, 0, "Should extract entities")
        XCTAssertGreaterThan(result.edgesCreated, 0, "Should create edges")
        XCTAssertGreaterThan(result.duration, 0)

        // Event assertions
        let startEvents = events.filter {
            if case .fileStarted = $0 { return true }
            return false
        }
        XCTAssertEqual(startEvents.count, 1)

        let completedEvents = events.filter {
            if case .fileCompleted = $0 { return true }
            return false
        }
        XCTAssertEqual(completedEvents.count, 1)

        let pipelineCompleted = events.filter {
            if case .completed = $0 { return true }
            return false
        }
        XCTAssertEqual(pipelineCompleted.count, 1)

        // Verify document was persisted to DB using hash lookup
        let contentHash = DuplicateDetector.hash(text: content)
        let storedDoc = try await db.read { database in
            try DocumentRepository().findByHash(in: database, contentHash: contentHash)
        }
        XCTAssertNotNil(storedDoc, "Document should be persisted in DB")
        XCTAssertEqual(storedDoc?.title, "contracts-brief")
        XCTAssertEqual(storedDoc?.documentType, .caseBrief, "Should classify as case brief")
        XCTAssertEqual(storedDoc?.fileType, .txt)

        guard let doc = storedDoc else { return }

        // Verify a document-representative node exists via AutoLinker
        let docNode = try await graphEngine.getNode(id: doc.id)
        XCTAssertNotNil(docNode, "AutoLinker should create a doc-representative node")
        XCTAssertEqual(docNode?.nodeType, .note)

        // Verify case citation nodes were created
        let caseNodes = try await db.read { database in
            try NodeRepository().findByType(in: database, type: .case_)
        }
        XCTAssertGreaterThan(caseNodes.count, 0, "Should have case citation nodes")
        XCTAssertTrue(caseNodes.contains(where: { $0.name.contains("Hadley") }),
                      "Should have a Hadley node")

        // Verify concept nodes were created
        let conceptNodes = try await db.read { database in
            try NodeRepository().findByType(in: database, type: .concept)
        }
        XCTAssertGreaterThan(conceptNodes.count, 0, "Should have concept nodes for doctrines")

        // Verify edges link entities to the document node
        let edgesToDoc = try await graphEngine.getEdges(to: doc.id)
        XCTAssertGreaterThan(edgesToDoc.count, 0, "Entities should link to the document")

        // All edges should be .discusses type
        for edge in edgesToDoc {
            XCTAssertEqual(edge.edgeType, .discusses)
        }
    }

    func testFullPipelineWithMarkdown() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LKCTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let tortsFile = tempDir.appendingPathComponent("torts-notes.md")
        try """
        # Torts I — Class Notes — Week 3

        ## Negligence: Duty and Breach

        The landmark case Palsgraf v. Long Island Railroad Co. established
        the foreseeability test. Judge Andrews' dissent argued for a broader standard.

        The Learned Hand formula from United States v. Carroll Towing Co. (1947):
        - B < P x L → negligence exists

        ### Res Ipsa Loquitur

        The doctrine of res ipsa loquitur allows an inference of negligence.
        See Byrne v. Boadle (1863).

        ## Causation

        The standard of care varies. The principle of foreseeability from Palsgraf
        applies. Under § 402A of the Restatement, strict liability applies.
        The Due Process Clause of the Fourteenth Amendment limits punitive damages.
        """.write(to: tortsFile, atomically: true, encoding: .utf8)

        let result = try await pipeline.ingest(files: [tortsFile]) { _ in }

        XCTAssertEqual(result.documentsProcessed, 1)
        XCTAssertEqual(result.documentsFailed, 0)
        XCTAssertGreaterThan(result.nodesCreated, 3, "Should extract multiple entities from torts notes")
        XCTAssertGreaterThan(result.edgesCreated, 3, "Should create edges for each entity")
    }

    // MARK: - Deduplication

    func testDuplicateDetection() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LKCTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let content = "Palsgraf v. Long Island Railroad established the foreseeability test."
        let file1 = tempDir.appendingPathComponent("file1.txt")
        let file2 = tempDir.appendingPathComponent("file2.txt")
        try content.write(to: file1, atomically: true, encoding: .utf8)
        try content.write(to: file2, atomically: true, encoding: .utf8)

        var failedFiles: [String] = []

        let result = try await pipeline.ingest(files: [file1, file2]) { event in
            if case .fileFailed(let filename, _) = event {
                failedFiles.append(filename)
            }
        }

        XCTAssertEqual(result.documentsProcessed, 1, "Only first file should be processed")
        XCTAssertEqual(result.documentsFailed, 1, "Second file should be rejected as duplicate")
        XCTAssertEqual(failedFiles.count, 1)
        XCTAssertEqual(failedFiles.first, "file2.txt")
    }

    // MARK: - Multi-File Batch

    func testBatchIngestionWithMultipleFiles() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LKCTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let file1 = tempDir.appendingPathComponent("torts.txt")
        try """
        Palsgraf v. Long Island Railroad Co. established the foreseeability test
        for determining duty in negligence cases.
        The doctrine of res ipsa loquitur allows an inference of negligence.
        """.write(to: file1, atomically: true, encoding: .utf8)

        let file2 = tempDir.appendingPathComponent("contracts.txt")
        try """
        Hadley v. Baxendale established the principle of foreseeability in contract damages.
        The rule of mitigation requires plaintiffs to minimize losses.
        """.write(to: file2, atomically: true, encoding: .utf8)

        let file3 = tempDir.appendingPathComponent("conlaw.md")
        try """
        # Constitutional Law Notes
        The Due Process Clause of the Fourteenth Amendment protects liberty.
        See BMW of North America v. Gore (1996) for punitive damages limits.
        """.write(to: file3, atomically: true, encoding: .utf8)

        var progressUpdates: [(completed: Int, total: Int)] = []

        let result = try await pipeline.ingest(files: [file1, file2, file3]) { event in
            if case .overallProgress(let completed, let total, _) = event {
                progressUpdates.append((completed, total))
            }
        }

        XCTAssertEqual(result.documentsProcessed, 3)
        XCTAssertEqual(result.documentsFailed, 0)
        XCTAssertGreaterThan(result.nodesCreated, 5, "Should have entities from all 3 docs")
        XCTAssertGreaterThan(result.edgesCreated, 5, "Should have edges from all 3 docs")

        // Progress updates should track all 3 files
        XCTAssertEqual(progressUpdates.count, 3)
        XCTAssertEqual(progressUpdates.last?.total, 3)
    }

    // MARK: - Cross-Document Entity Linking via AutoLinker

    func testCrossDocumentEntityLinking() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LKCTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Both files mention Palsgraf — the AutoLinker should reuse the same node
        let file1 = tempDir.appendingPathComponent("torts-week1.txt")
        try """
        Palsgraf v. Long Island Railroad Co. established the foreseeability test
        for determining duty in negligence cases.
        """.write(to: file1, atomically: true, encoding: .utf8)

        let file2 = tempDir.appendingPathComponent("torts-week2.txt")
        try """
        The rule of foreseeability from Palsgraf v. Long Island Railroad Co.
        also applies to proximate cause analysis.
        """.write(to: file2, atomically: true, encoding: .utf8)

        let _ = try await pipeline.ingest(files: [file1, file2]) { _ in }

        // Count Palsgraf nodes — exact name match in AutoLinker should link to existing
        let palsgrafNodes = try await db.read { database in
            try NodeRepository().findByCanonicalName(
                in: database,
                name: "palsgraf v. long island railroad co."
            )
        }
        XCTAssertEqual(palsgrafNodes.count, 1,
                       "AutoLinker should reuse existing Palsgraf node via exact canonical name match")

        // The Palsgraf node should be linked to both documents via edges
        let palsgrafNodeId = palsgrafNodes.first!.id
        let edgesFromPalsgraf = try await graphEngine.getEdges(from: palsgrafNodeId)
        XCTAssertEqual(edgesFromPalsgraf.count, 2,
                       "Palsgraf should have edges to both document nodes")
    }

    // MARK: - SHA-256 Hash Consistency

    func testDuplicateDetectorHash() {
        let text = "The quick brown fox jumps over the lazy dog"
        let hash1 = DuplicateDetector.hash(text: text)
        let hash2 = DuplicateDetector.hash(text: text)
        XCTAssertEqual(hash1, hash2, "Same text should produce same hash")

        let hash3 = DuplicateDetector.hash(text: text + ".")
        XCTAssertNotEqual(hash1, hash3, "Different text should produce different hash")

        XCTAssertEqual(hash1.count, 64, "SHA-256 hex digest should be 64 characters")
    }

    // MARK: - Course Detection

    func testCourseDetectorWithContentKeywords() async throws {
        let tortsDoc = Document(
            title: "Torts Notes Week 1",
            filePath: "/docs/torts-week1.txt",
            fileType: .txt,
            contentHash: "abc123",
            rawText: "Negligence requires duty, breach, causation, and damages. The reasonable person standard applies."
        )
        let tortsDoc2 = Document(
            title: "Torts Notes Week 2",
            filePath: "/docs/torts-week2.txt",
            fileType: .txt,
            contentHash: "def456",
            rawText: "Strict liability applies to abnormally dangerous activities. Trespass to land requires intent."
        )
        let contractsDoc = Document(
            title: "Contracts Brief",
            filePath: "/docs/contracts-brief.txt",
            fileType: .txt,
            contentHash: "ghi789",
            rawText: "Consideration is required for a valid contract. Offer and acceptance form the basis."
        )
        let contractsDoc2 = Document(
            title: "Contracts Notes",
            filePath: "/docs/contracts-notes.txt",
            fileType: .txt,
            contentHash: "jkl012",
            rawText: "Breach of contract damages include expectation, reliance, and restitution."
        )

        let courses = try await pipeline.detectCourses(documents: [
            tortsDoc, tortsDoc2, contractsDoc, contractsDoc2
        ])

        XCTAssertGreaterThan(courses.count, 0, "Should detect at least one course grouping")
    }

    // MARK: - Single File Ingestion

    func testIngestSingle() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LKCTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let file = tempDir.appendingPathComponent("single-doc.txt")
        try """
        Marbury v. Madison (1803) established the principle of judicial review.
        The doctrine of separation of powers is fundamental to constitutional law.
        """.write(to: file, atomically: true, encoding: .utf8)

        let doc = try await pipeline.ingestSingle(file: file)

        XCTAssertEqual(doc.title, "single-doc")
        XCTAssertEqual(doc.fileType, .txt)
        XCTAssertFalse(doc.id.isEmpty)
        XCTAssertFalse(doc.contentHash.isEmpty)

        // Ingesting the same file again should throw duplicateDocument
        do {
            let _ = try await pipeline.ingestSingle(file: file)
            XCTFail("Should throw duplicateDocument for identical content")
        } catch let error as LKCError {
            if case .duplicateDocument = error {
                // Expected
            } else {
                XCTFail("Expected duplicateDocument error, got \(error)")
            }
        }
    }
}
