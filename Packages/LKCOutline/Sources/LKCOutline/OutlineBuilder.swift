import Foundation
import LKCCore
import LKCGraph

/// Converts knowledge-graph topology into a hierarchical outline structure.
///
/// `OutlineBuilder` takes a ``GraphSubset`` (typically a course subgraph) and produces
/// an ordered array of ``OutlineSection`` values. Concept nodes become top-level sections,
/// with related rule and case nodes nested beneath them as subsections. Sections are flagged
/// for thin coverage when they have fewer than two associated source nodes.
public struct OutlineBuilder: Sendable {

    public init() {}

    /// Builds a hierarchical section array from a graph subset.
    ///
    /// The algorithm:
    /// 1. Extracts all ``NodeType/concept`` nodes as top-level sections, sorted alphabetically.
    /// 2. For each concept, finds related nodes via edges in the subgraph.
    /// 3. Creates subsections for related ``NodeType/rule`` nodes.
    /// 4. Creates subsections for related ``NodeType/case_`` nodes.
    /// 5. Flags sections as thin coverage if they reference fewer than 2 source nodes.
    ///
    /// - Parameter subgraph: The ``GraphSubset`` to build the outline from.
    /// - Returns: A flat array of ``OutlineSection`` values with parent-child relationships
    ///   expressed via ``OutlineSection/parentId``.
    public func buildHierarchy(from subgraph: GraphSubset) -> [OutlineSection] {
        var sections: [OutlineSection] = []

        // Get concept nodes as top-level sections
        let concepts = subgraph.nodes
            .filter { $0.nodeType == .concept }
            .sorted { $0.name < $1.name }

        for (index, concept) in concepts.enumerated() {
            let sectionId = UUID().uuidString

            // Find related nodes (rules, cases connected to this concept)
            let relatedEdges = subgraph.edges.filter {
                $0.sourceNodeId == concept.id || $0.targetNodeId == concept.id
            }
            let relatedNodeIds = Set(
                relatedEdges.flatMap { [$0.sourceNodeId, $0.targetNodeId] }
                    .filter { $0 != concept.id }
            )
            let relatedNodes = subgraph.nodes.filter { relatedNodeIds.contains($0.id) }

            // Create top-level section for concept
            let allSourceNodeIds = [concept.id] + Array(relatedNodeIds)
            let section = OutlineSection(
                id: sectionId,
                outlineId: "",  // Will be set by OutlineEngine
                parentId: nil,
                title: concept.name,
                content: concept.description,
                contentSource: .generated,
                sortOrder: index,
                depth: 0,
                sourceNodeIds: allSourceNodeIds,
                gapFlag: relatedNodes.count < 2,
                updatedAt: Date()
            )
            sections.append(section)

            // Create subsections for rules
            let rules = relatedNodes
                .filter { $0.nodeType == .rule }
                .sorted { $0.name < $1.name }
            for (ruleIndex, rule) in rules.enumerated() {
                let ruleSection = OutlineSection(
                    id: UUID().uuidString,
                    outlineId: "",
                    parentId: sectionId,
                    title: rule.name,
                    content: rule.description,
                    contentSource: .generated,
                    sortOrder: ruleIndex,
                    depth: 1,
                    sourceNodeIds: [rule.id],
                    gapFlag: false,
                    updatedAt: Date()
                )
                sections.append(ruleSection)
            }

            // Create subsections for cases
            let cases = relatedNodes
                .filter { $0.nodeType == .case_ }
                .sorted { $0.name < $1.name }
            for (caseIndex, caseNode) in cases.enumerated() {
                let caseSection = OutlineSection(
                    id: UUID().uuidString,
                    outlineId: "",
                    parentId: sectionId,
                    title: caseNode.name,
                    content: caseNode.description,
                    contentSource: .generated,
                    sortOrder: rules.count + caseIndex,
                    depth: 1,
                    sourceNodeIds: [caseNode.id],
                    gapFlag: false,
                    updatedAt: Date()
                )
                sections.append(caseSection)
            }
        }

        return sections
    }
}
