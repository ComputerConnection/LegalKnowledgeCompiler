import Foundation

// MARK: - NodeFilter

public struct NodeFilter: Sendable {
    public let courseIds: [String]?
    public let nodeTypes: [NodeType]?
    public let dateRange: ClosedRange<Date>?
    public let minConfidence: Double?
    public let searchText: String?

    public init(
        courseIds: [String]? = nil,
        nodeTypes: [NodeType]? = nil,
        dateRange: ClosedRange<Date>? = nil,
        minConfidence: Double? = nil,
        searchText: String? = nil
    ) {
        self.courseIds = courseIds
        self.nodeTypes = nodeTypes
        self.dateRange = dateRange
        self.minConfidence = minConfidence
        self.searchText = searchText
    }
}
