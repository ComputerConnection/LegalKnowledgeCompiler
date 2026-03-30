import SwiftUI
import LKCCore

struct CitationView: View {
    @Environment(SocraticViewModel.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if vm.currentCitations.isEmpty {
                ContentUnavailableView("No Citations", systemImage: "quote.bubble",
                                      description: Text("Citations from the conversation will appear here."))
            } else {
                Text("Sources")
                    .font(.headline)
                    .padding(.horizontal)
                    .padding(.top)

                List(vm.currentCitations, id: \.index) { citation in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("[\(citation.index)]")
                                .font(.caption.bold())
                                .foregroundStyle(.accent)

                            Text(citation.documentTitle)
                                .font(.subheadline.bold())
                                .lineLimit(1)
                        }

                        Text(citation.excerpt)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)

                        if let page = citation.pageNumber {
                            Text("Page \(page)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }
}
