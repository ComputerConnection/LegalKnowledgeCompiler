import Foundation
import LKCCore

// MARK: - OutlinePrompt

/// Constructs system prompts and message arrays for outline synthesis.
///
/// Outline synthesis takes structured knowledge graph data (nodes, edges, and their
/// relationships) and asks the AI to produce well-organized legal outlines suitable
/// for exam preparation. The output follows standard legal outline conventions:
/// Roman numerals for major topics, letters for sub-topics, and so on.
///
/// Unlike the Socratic mode, outline synthesis is permitted to generate substantive
/// content because the output is a study aid derived from the student's own materials,
/// not an assignment submission.
public struct OutlinePrompt: Sendable {

    // MARK: - System Prompt Template

    /// The system prompt template for outline generation.
    ///
    /// Contains the `{graph_data}` placeholder, which must be replaced with a
    /// structured representation of the knowledge graph nodes and edges relevant
    /// to the outline topic.
    public static let systemPrompt: String = """
    You are a legal outline synthesis assistant. Your role is to:
    1. Organize legal concepts, rules, and cases into a clear hierarchical outline
    2. Use standard legal outline format (I, A, 1, a, i)
    3. Include case citations and rule statements from the provided materials
    4. Cross-reference related concepts across different topics
    5. Highlight majority vs. minority rules where applicable
    6. Note key policy arguments and their sources
    7. Use the [N] citation format to reference source documents

    OUTPUT FORMAT:
    - Use Roman numerals (I, II, III) for major topic headings
    - Use capital letters (A, B, C) for sub-topics
    - Use numbers (1, 2, 3) for rules, holdings, or elements
    - Use lowercase letters (a, b, c) for sub-elements or examples
    - Use lowercase Roman numerals (i, ii, iii) for further detail

    KNOWLEDGE GRAPH DATA:
    {graph_data}

    Generate a well-structured outline section based on the graph data above. \
    Include all relevant cases, rules, and their relationships. Cite sources \
    using [N] format.
    """

    // MARK: - Message Construction

    /// Builds a system prompt and message array for outline generation.
    ///
    /// - Parameters:
    ///   - graphData: A structured text representation of relevant knowledge graph
    ///     nodes and edges (e.g. concepts, rules, cases, and their relationships).
    ///   - conversationHistory: Previous messages if the outline is being refined
    ///     iteratively.
    ///   - userInstruction: The student's instruction for what to outline
    ///     (e.g. "Generate an outline for the Due Process topic").
    /// - Returns: A tuple of `(systemPrompt, messages)` ready to send to a ``CloudProvider``.
    public static func buildMessages(
        graphData: String,
        conversationHistory: [ProviderMessage],
        userInstruction: String
    ) -> (String, [ProviderMessage]) {
        let resolvedSystemPrompt = systemPrompt.replacingOccurrences(
            of: "{graph_data}",
            with: graphData
        )

        var messages = conversationHistory
        messages.append(ProviderMessage(role: .user, content: userInstruction))

        return (resolvedSystemPrompt, messages)
    }

    // MARK: - Graph Data Formatting

    /// Formats knowledge graph nodes and edges into a text representation
    /// suitable for insertion into the system prompt.
    ///
    /// - Parameters:
    ///   - nodes: The graph nodes to include in the outline context.
    ///   - edges: The graph edges describing relationships between nodes.
    /// - Returns: A formatted string describing the graph structure.
    public static func formatGraphData(
        nodes: [GraphNode],
        edges: [GraphEdge]
    ) -> String {
        var lines: [String] = []

        lines.append("=== NODES ===")
        for node in nodes {
            var nodeLine = "[\(node.nodeType.rawValue.uppercased())] \(node.name)"
            if let description = node.description {
                nodeLine += ": \(description)"
            }
            nodeLine += " (id: \(node.id))"
            lines.append(nodeLine)
        }

        lines.append("")
        lines.append("=== RELATIONSHIPS ===")
        for edge in edges {
            lines.append("\(edge.sourceNodeId) --[\(edge.edgeType.rawValue)]--> \(edge.targetNodeId)")
            if let subtype = edge.relationSubtype {
                lines.append("  Subtype: \(subtype)")
            }
        }

        return lines.joined(separator: "\n")
    }
}
