import SwiftUI
import LKCCore

struct SearchBar: View {
    @State private var searchText: String = ""
    @State private var isSearching: Bool = false
    @State private var results: [SearchResult] = []
    @Environment(DependencyContainer.self) private var container

    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search your materials...", text: $searchText)
                .textFieldStyle(.plain)
                .onSubmit {
                    Task { await search() }
                }

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    results = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.fill.tertiary)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .frame(width: 250)
        .popover(isPresented: .init(
            get: { !results.isEmpty },
            set: { if !$0 { results = [] } }
        )) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(results) { result in
                    Button {
                        // TODO: Navigate to result
                        results = []
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.title)
                                .font(.subheadline)
                            Text(result.excerpt)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
            .frame(width: 300)
        }
    }

    private func search() async {
        guard !searchText.isEmpty else { return }
        do {
            results = try await container.graphEngine.fullTextSearch(query: searchText)
        } catch {
            print("[SearchBar] Search failed: \(error)")
        }
    }
}
