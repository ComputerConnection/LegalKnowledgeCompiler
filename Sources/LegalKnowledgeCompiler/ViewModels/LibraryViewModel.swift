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
                try DocumentRepository().listAll(in: database)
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
                try NodeRepository().findBySourceDoc(in: database, documentId: documentId)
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
}
