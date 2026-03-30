import SwiftUI
import LKCCore

struct LibraryView: View {
    @Environment(LibraryViewModel.self) private var vm
    @Binding var selectedItemId: String?
    @State private var sortOrder: SortOrder = .dateNewest
    @State private var filterCourse: String?

    enum SortOrder: String, CaseIterable {
        case dateNewest = "Newest"
        case dateOldest = "Oldest"
        case titleAZ = "A-Z"
        case titleZA = "Z-A"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Filter bar
            HStack {
                Picker("Sort", selection: $sortOrder) {
                    ForEach(SortOrder.allCases, id: \.self) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)

                Spacer()

                Menu {
                    Button("All Courses") { filterCourse = nil }
                    Divider()
                    ForEach(vm.courses, id: \.id) { course in
                        Button(course.name) { filterCourse = course.id }
                    }
                } label: {
                    Label(filterCourse == nil ? "All Courses" : "Filtered", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            Divider()

            // Document list
            List(vm.filteredDocuments, id: \.id, selection: $selectedItemId) { doc in
                VStack(alignment: .leading, spacing: 4) {
                    Text(doc.title)
                        .font(.headline)
                        .lineLimit(1)

                    HStack {
                        if let docType = doc.documentType {
                            Text(docType.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.fill.tertiary)
                                .clipShape(Capsule())
                        }

                        Text(doc.fileType.rawValue.uppercased())
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        if let wordCount = doc.wordCount {
                            Text("\(wordCount) words")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(doc.ingestedAt, style: .relative)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .navigationTitle("Library")
        .task {
            await vm.loadDocuments()
        }
    }
}
