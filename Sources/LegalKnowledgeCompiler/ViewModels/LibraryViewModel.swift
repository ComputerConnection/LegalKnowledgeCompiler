import Foundation
import SwiftUI
import LKCCore
import LKCDB
import LKCGraph

@Observable
public final class LibraryViewModel {
    private let db: DatabaseActor
    private let graphEngine: GraphEngine

    public var documents: [Document] = []
    public var courses: [Course] = []
    public var filteredDocuments: [Document] = []
    public var isLoading: Bool = false

    public init(db: DatabaseActor, graphEngine: GraphEngine) {
        self.db = db
        self.graphEngine = graphEngine
    }

    @MainActor
    public func loadDocuments() async {
        isLoading = true
        defer { isLoading = false }

        do {
            documents = try await db.read { database in
                let rows = try Row.fetchAll(database, sql: """
                    SELECT * FROM documents ORDER BY ingested_at DESC
                """)
                return rows.compactMap { Self.documentFromRow($0) }
            }
            filteredDocuments = documents

            courses = try await db.read { database in
                try CourseRepository().listAll(in: database)
            }
        } catch {
            print("[LibraryViewModel] Failed to load: \(error)")
        }
    }

    @MainActor
    public func loadDocument(id: String) async -> Document? {
        do {
            return try await db.read { database in
                try DocumentRepository().get(in: database, id: id)
            }
        } catch {
            print("[LibraryViewModel] Failed to load document \(id): \(error)")
            return nil
        }
    }

    @MainActor
    public func loadRelatedNodes(documentId: String) async -> [GraphNode] {
        do {
            return try await db.read { database in
                let rows = try Row.fetchAll(database, sql: """
                    SELECT gn.* FROM graph_nodes gn
                    WHERE gn.source_doc_id = ?
                    ORDER BY gn.name
                """, arguments: [documentId])
                return rows.compactMap { Self.nodeFromRow($0) }
            }
        } catch {
            print("[LibraryViewModel] Failed to load related nodes: \(error)")
            return []
        }
    }

    public func filterByCourse(_ courseId: String?) {
        if let courseId = courseId {
            filteredDocuments = documents.filter { $0.courseId == courseId }
        } else {
            filteredDocuments = documents
        }
    }

    private static let dateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static func documentFromRow(_ row: Row) -> Document? {
        guard let id: String = row["id"],
              let title: String = row["title"],
              let filePath: String = row["file_path"],
              let fileTypeStr: String = row["file_type"],
              let fileType = FileType(rawValue: fileTypeStr),
              let contentHash: String = row["content_hash"],
              let ingestedAtStr: String = row["ingested_at"],
              let ingestedAt = dateFormatter.date(from: ingestedAtStr),
              let updatedAtStr: String = row["updated_at"],
              let updatedAt = dateFormatter.date(from: updatedAtStr) else { return nil }

        return Document(
            id: id, courseId: row["course_id"], title: title, filePath: filePath,
            fileType: fileType,
            documentType: (row["document_type"] as String?).flatMap { DocumentType(rawValue: $0) },
            contentHash: contentHash, rawText: row["raw_text"],
            pageCount: row["page_count"], wordCount: row["word_count"],
            ingestedAt: ingestedAt, updatedAt: updatedAt
        )
    }

    private static func nodeFromRow(_ row: Row) -> GraphNode? {
        guard let id: String = row["id"],
              let typeStr: String = row["node_type"],
              let nodeType = NodeType(rawValue: typeStr),
              let name: String = row["name"],
              let createdAtStr: String = row["created_at"],
              let createdAt = dateFormatter.date(from: createdAtStr),
              let updatedAtStr: String = row["updated_at"],
              let updatedAt = dateFormatter.date(from: updatedAtStr) else { return nil }

        let metadata: [String: String]? = (row["metadata"] as String?).flatMap {
            try? JSONDecoder().decode([String: String].self, from: Data($0.utf8))
        }

        return GraphNode(
            id: id, nodeType: nodeType, name: name,
            description: row["description"], canonicalName: row["canonical_name"],
            sourceDocId: row["source_doc_id"], courseId: row["course_id"],
            confidence: row["confidence"] ?? 1.0, metadata: metadata,
            createdAt: createdAt, updatedAt: updatedAt
        )
    }
}
