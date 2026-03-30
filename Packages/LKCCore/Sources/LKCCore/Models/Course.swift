import Foundation

// MARK: - Course

public struct Course: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public var name: String
    public var professor: String?
    public var semester: String?
    public var color: String?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        professor: String? = nil,
        semester: String? = nil,
        color: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.professor = professor
        self.semester = semester
        self.color = color
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case professor
        case semester
        case color
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}
