import SwiftUI
import LKCCore
import LKCIngest

struct ProgressFeed: View {
    let events: [IngestionEvent]

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                HStack(spacing: 8) {
                    Image(systemName: iconForEvent(event))
                        .foregroundStyle(colorForEvent(event))
                        .frame(width: 16)

                    Text(descriptionForEvent(event))
                        .font(.caption.monospaced())
                        .foregroundStyle(.primary)

                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 2)
            }
        }
        .padding(.vertical, 8)
    }

    private func iconForEvent(_ event: IngestionEvent) -> String {
        switch event {
        case .fileStarted: return "doc.badge.clock"
        case .fileCompleted: return "checkmark.circle"
        case .fileFailed: return "xmark.circle"
        case .courseDetected: return "folder.badge.plus"
        case .entityExtracted: return "link"
        case .linkCreated: return "arrow.triangle.branch"
        case .overallProgress: return "chart.bar"
        case .completed: return "checkmark.seal"
        }
    }

    private func colorForEvent(_ event: IngestionEvent) -> Color {
        switch event {
        case .fileStarted: return .blue
        case .fileCompleted: return .green
        case .fileFailed: return .red
        case .courseDetected: return .purple
        case .entityExtracted: return .orange
        case .linkCreated: return .cyan
        case .overallProgress: return .secondary
        case .completed: return .green
        }
    }

    private func descriptionForEvent(_ event: IngestionEvent) -> String {
        switch event {
        case .fileStarted(let name): return "Processing \(name)..."
        case .fileCompleted(let name, let count): return "\(name) done (\(count) entities)"
        case .fileFailed(let name, let error): return "\(name) failed: \(error.localizedDescription)"
        case .courseDetected(let name, let count): return "Course detected: \(name) (\(count) docs)"
        case .entityExtracted(let entity, let type): return "Found \(type.rawValue): \(entity)"
        case .linkCreated(let source, let target, let type): return "Linked: \(source) -[\(type.rawValue)]-> \(target)"
        case .overallProgress(let done, let total, _): return "Progress: \(done)/\(total)"
        case .completed(let result): return "Done: \(result.documentsProcessed) docs, \(result.nodesCreated) nodes"
        }
    }
}
