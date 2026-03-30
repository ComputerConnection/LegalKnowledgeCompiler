import Foundation
import LKCCore
import LKCDB
import LKCML
import LKCGraph

// MARK: - IngestionEvent

/// Events emitted by the ``IngestionPipeline`` to report progress during batch ingestion.
///
/// Consumers (typically the UI layer) subscribe to these events via the progress callback
/// passed to ``IngestionPipeline/ingest(files:progress:)``.
public enum IngestionEvent: Sendable {
    /// Emitted when a file begins processing.
    case fileStarted(filename: String)

    /// Emitted when a file has been successfully processed.
    case fileCompleted(filename: String, entities: Int)

    /// Emitted when a file fails to process.
    case fileFailed(filename: String, error: LKCError)

    /// Emitted periodically to report overall progress across all files.
    case overallProgress(completed: Int, total: Int, percent: Double)

    /// Emitted when the entire pipeline completes.
    case completed(result: IngestionResult)
}

// MARK: - IngestionResult

/// Summary statistics returned after a batch ingestion completes.
public struct IngestionResult: Sendable {
    /// The number of documents successfully processed.
    public let documentsProcessed: Int

    /// The number of documents that failed processing.
    public let documentsFailed: Int

    /// The number of graph nodes created during processing.
    public let nodesCreated: Int

    /// The number of graph edges created during processing.
    public let edgesCreated: Int

    /// The courses detected from the ingested documents.
    public let coursesDetected: [DetectedCourse]

    /// The total wall-clock duration of the ingestion in seconds.
    public let duration: TimeInterval

    public init(
        documentsProcessed: Int,
        documentsFailed: Int,
        nodesCreated: Int,
        edgesCreated: Int,
        coursesDetected: [DetectedCourse],
        duration: TimeInterval
    ) {
        self.documentsProcessed = documentsProcessed
        self.documentsFailed = documentsFailed
        self.nodesCreated = nodesCreated
        self.edgesCreated = edgesCreated
        self.coursesDetected = coursesDetected
        self.duration = duration
    }
}

// MARK: - DetectedCourse

/// A course detected by the ``CourseDetector`` from document content and metadata.
public struct DetectedCourse: Sendable {
    /// The suggested name for the course.
    public let name: String

    /// The IDs of documents that appear to belong to this course.
    public let documentIds: [String]

    /// The confidence level of the detection (0.0 to 1.0).
    public let confidence: Double

    public init(name: String, documentIds: [String], confidence: Double) {
        self.name = name
        self.documentIds = documentIds
        self.confidence = confidence
    }
}

// MARK: - IngestionPipeline

/// The main orchestrator for ingesting legal documents into the knowledge graph.
///
/// `IngestionPipeline` coordinates the full ingestion workflow:
/// 1. **Parsing** -- selects the appropriate ``DocumentParser`` based on file type.
/// 2. **Deduplication** -- computes a SHA-256 content hash and checks for existing documents.
/// 3. **Persistence** -- creates a ``Document`` record in the database.
/// 4. **Entity extraction** -- uses ``MLXActor`` to extract legal entities from the text.
/// 5. **Graph linking** -- uses ``GraphEngine/autoLink(document:entities:)`` to link entities
///    to the knowledge graph.
///
/// ## Usage
/// ```swift
/// let pipeline = IngestionPipeline(db: dbActor, mlx: mlxActor, graphEngine: graphEngine)
/// let result = try await pipeline.ingest(files: fileURLs) { event in
///     print(event)
/// }
/// ```
public final class IngestionPipeline: Sendable {
    private let db: DatabaseActor
    private let mlx: MLXActor
    private let graphEngine: GraphEngine

    /// Creates a new ingestion pipeline.
    ///
    /// - Parameters:
    ///   - db: The database actor for document persistence.
    ///   - mlx: The MLX actor for entity extraction and classification.
    ///   - graphEngine: The graph engine for auto-linking extracted entities.
    public init(db: DatabaseActor, mlx: MLXActor, graphEngine: GraphEngine) {
        self.db = db
        self.mlx = mlx
        self.graphEngine = graphEngine
    }

    /// Ingests a batch of files into the knowledge graph.
    ///
    /// For each file, the pipeline:
    /// 1. Parses the file content using the appropriate parser.
    /// 2. Checks for duplicate documents by content hash.
    /// 3. Creates a ``Document`` record in the database.
    /// 4. Extracts legal entities using the MLX model.
    /// 5. Auto-links entities to the knowledge graph.
    ///
    /// Progress is reported via the `progress` callback, which is called on
    /// an unspecified queue. The callback is marked `@Sendable` to ensure
    /// thread safety.
    ///
    /// - Parameters:
    ///   - files: An array of file URLs to ingest.
    ///   - progress: A callback invoked with ``IngestionEvent`` values as processing proceeds.
    /// - Returns: An ``IngestionResult`` summarizing the batch.
    /// - Throws: Only throws for unrecoverable errors. Individual file failures are reported
    ///   via the `progress` callback and reflected in the result's `documentsFailed` count.
    public func ingest(
        files: [URL],
        progress: @escaping @Sendable (IngestionEvent) -> Void
    ) async throws -> IngestionResult {
        let startTime = Date()
        var processed = 0
        var failed = 0
        var nodesCreated = 0
        var edgesCreated = 0
        var ingestedDocuments: [Document] = []

        for (index, file) in files.enumerated() {
            do {
                progress(.fileStarted(filename: file.lastPathComponent))

                // 1. Parse content based on file type
                let parser = parserFor(file: file)
                let parsed = try await parser.parse(url: file)

                // 2. Check for duplicates
                let hash = DuplicateDetector.hash(text: parsed.text)
                let existing = try await db.read { db in
                    try DocumentRepository().findByHash(in: db, contentHash: hash)
                }
                if existing != nil {
                    progress(.fileFailed(
                        filename: file.lastPathComponent,
                        error: .duplicateDocument(hash: hash)
                    ))
                    failed += 1
                    continue
                }

                // 3. Determine file type from extension
                let fileType = fileTypeFor(url: file)

                // 4. Classify the document type
                var documentType: DocumentType? = nil
                do {
                    documentType = try await mlx.classifyDocument(text: String(parsed.text.prefix(2000)))
                } catch {
                    // Classification failure is non-fatal; proceed with unknown type
                    documentType = .unknown
                }

                // 5. Create document record
                let doc = Document(
                    id: UUID().uuidString,
                    courseId: nil,
                    title: parsed.title ?? file.deletingPathExtension().lastPathComponent,
                    filePath: file.path,
                    fileType: fileType,
                    documentType: documentType,
                    contentHash: hash,
                    rawText: parsed.text,
                    pageCount: parsed.pageCount,
                    wordCount: parsed.wordCount,
                    ingestedAt: Date(),
                    updatedAt: Date()
                )

                try await db.write { db in
                    try DocumentRepository().create(in: db, document: doc)
                }
                ingestedDocuments.append(doc)

                // 6. Extract entities via MLX
                let entities = try await mlx.extractEntities(text: parsed.text)

                // 7. Auto-link to graph
                let linkResult = try await graphEngine.autoLink(document: doc, entities: entities)

                nodesCreated += linkResult.newNodeCount
                edgesCreated += linkResult.edges.count
                processed += 1

                progress(.fileCompleted(
                    filename: file.lastPathComponent,
                    entities: entities.count
                ))
            } catch {
                failed += 1
                progress(.fileFailed(
                    filename: file.lastPathComponent,
                    error: .parseError(
                        filename: file.lastPathComponent,
                        reason: error.localizedDescription
                    )
                ))
            }

            // Emit progress for both success and failure
            progress(.overallProgress(
                completed: index + 1,
                total: files.count,
                percent: Double(index + 1) / Double(files.count) * 100
            ))
        }

        // Detect courses from ingested documents
        let detectedCourses = (try? await detectCourses(documents: ingestedDocuments)) ?? []

        let duration = Date().timeIntervalSince(startTime)
        let result = IngestionResult(
            documentsProcessed: processed,
            documentsFailed: failed,
            nodesCreated: nodesCreated,
            edgesCreated: edgesCreated,
            coursesDetected: detectedCourses,
            duration: duration
        )

        progress(.completed(result: result))
        return result
    }

    /// Ingests a single file and returns the created ``Document``.
    ///
    /// This is a convenience method that wraps ``ingest(files:progress:)`` for
    /// single-file workflows.
    ///
    /// - Parameter file: The URL of the file to ingest.
    /// - Returns: The created ``Document`` record.
    /// - Throws: ``LKCError/parseError(filename:reason:)`` if parsing fails,
    ///   ``LKCError/duplicateDocument(hash:)`` if the document already exists.
    public func ingestSingle(file: URL) async throws -> Document {
        let parser = parserFor(file: file)
        let parsed = try await parser.parse(url: file)

        let hash = DuplicateDetector.hash(text: parsed.text)
        let existing = try await db.read { db in
            try DocumentRepository().findByHash(in: db, contentHash: hash)
        }
        if let existing {
            throw LKCError.duplicateDocument(hash: existing.contentHash)
        }

        let fileType = fileTypeFor(url: file)

        var documentType: DocumentType? = nil
        do {
            documentType = try await mlx.classifyDocument(text: String(parsed.text.prefix(2000)))
        } catch {
            documentType = .unknown
        }

        let doc = Document(
            id: UUID().uuidString,
            courseId: nil,
            title: parsed.title ?? file.deletingPathExtension().lastPathComponent,
            filePath: file.path,
            fileType: fileType,
            documentType: documentType,
            contentHash: hash,
            rawText: parsed.text,
            pageCount: parsed.pageCount,
            wordCount: parsed.wordCount,
            ingestedAt: Date(),
            updatedAt: Date()
        )

        let created = try await db.write { db in
            try DocumentRepository().create(in: db, document: doc)
        }

        // Extract entities and auto-link (best-effort)
        do {
            let entities = try await mlx.extractEntities(text: parsed.text)
            _ = try await graphEngine.autoLink(document: created, entities: entities)
        } catch {
            // Entity extraction failure is non-fatal for single-file ingestion
        }

        return created
    }

    /// Detects courses from a set of already-ingested documents.
    ///
    /// Delegates to ``CourseDetector`` which analyzes document titles, file paths,
    /// and content to group documents into probable courses.
    ///
    /// - Parameter documents: The documents to analyze for course grouping.
    /// - Returns: An array of ``DetectedCourse`` values with suggested groupings.
    public func detectCourses(documents: [Document]) async throws -> [DetectedCourse] {
        let detector = CourseDetector()
        return try await detector.detect(documents: documents)
    }

    // MARK: - Private Helpers

    /// Returns the appropriate parser for the given file URL based on its extension.
    private func parserFor(file: URL) -> any DocumentParser {
        let ext = file.pathExtension.lowercased()
        switch ext {
        case "pdf":
            return PDFParser()
        case "docx":
            return DocxParser()
        case "md", "markdown":
            return MarkdownParser()
        case "rtf":
            return RTFParser()
        case "txt":
            return PlainTextParser()
        default:
            // Fall back to plain text for unknown types
            return PlainTextParser()
        }
    }

    /// Maps a file URL extension to a ``FileType`` enum value.
    private func fileTypeFor(url: URL) -> FileType {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf": return .pdf
        case "docx": return .docx
        case "md", "markdown": return .md
        case "rtf": return .rtf
        case "txt": return .txt
        default: return .txt
        }
    }
}
