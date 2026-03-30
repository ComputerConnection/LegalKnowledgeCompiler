import Foundation
import LKCCore
import LKCGraph

/// Identifies outline sections with thin coverage in the knowledge graph.
///
/// A section is considered to have thin coverage when it references fewer than
/// a minimum number of source nodes, indicating that the student's materials
/// may not adequately cover that topic. The UI can highlight these sections
/// so the student knows where to focus additional study.
public struct GapDetector: Sendable {

    /// The minimum number of source nodes a section should reference to be
    /// considered adequately covered.
    private let minimumSourceNodes: Int

    /// Creates a new gap detector.
    ///
    /// - Parameter minimumSourceNodes: The threshold below which a section is flagged
    ///   as having thin coverage. Defaults to 2.
    public init(minimumSourceNodes: Int = 2) {
        self.minimumSourceNodes = minimumSourceNodes
    }

    /// Detects sections with thin coverage based on their source node counts.
    ///
    /// A section is flagged as a gap if:
    /// - It has no `sourceNodeIds`, or
    /// - Its `sourceNodeIds` count is below the ``minimumSourceNodes`` threshold.
    ///
    /// - Parameters:
    ///   - sections: The outline sections to analyze.
    ///   - subgraph: The course subgraph (currently used for potential future
    ///     cross-reference validation).
    /// - Returns: An array of ``OutlineSection`` values that have thin coverage.
    public func detectGaps(
        sections: [OutlineSection],
        subgraph: GraphSubset
    ) -> [OutlineSection] {
        return sections.filter { section in
            guard let sourceNodeIds = section.sourceNodeIds else {
                return true
            }
            return sourceNodeIds.count < minimumSourceNodes
        }
    }
}
