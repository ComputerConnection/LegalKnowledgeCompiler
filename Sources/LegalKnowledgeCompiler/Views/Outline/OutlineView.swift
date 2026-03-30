import SwiftUI
import LKCCore

struct OutlineView: View {
    @Environment(OutlineViewModel.self) private var vm
    @Environment(DependencyContainer.self) private var container
    @State private var selectedSectionId: String?

    var body: some View {
        VStack(spacing: 0) {
            if !container.hasAPIKey {
                ContentUnavailableView {
                    Label("API Key Required", systemImage: "key")
                } description: {
                    Text("Outline generation requires a Claude API key.\nSet it in Settings > API.")
                }
            } else if vm.courses.isEmpty {
                ContentUnavailableView("No Courses", systemImage: "book",
                                      description: Text("Import materials to create course outlines."))
            } else {
                // Course selector + outline view
                HStack {
                    Picker("Course", selection: Binding(
                        get: { vm.selectedCourseId },
                        set: { vm.selectedCourseId = $0 }
                    )) {
                        Text("Select Course").tag(nil as String?)
                        ForEach(vm.courses, id: \.id) { course in
                            Text(course.name).tag(course.id as String?)
                        }
                    }
                    .frame(width: 200)

                    Spacer()

                    if vm.isGenerating {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text(vm.progressMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        Task { await vm.generateOutline() }
                    } label: {
                        Label("Generate", systemImage: "sparkles")
                    }
                    .disabled(vm.selectedCourseId == nil || vm.isGenerating)

                    Menu {
                        Button("Markdown (.md)") { Task { await vm.export(format: .markdown) } }
                        Button("Word (.docx)") { Task { await vm.export(format: .docx) } }
                        Button("PDF (.pdf)") { Task { await vm.export(format: .pdf) } }
                        Divider()
                        Button("Graph Data (.json)") { Task { await vm.export(format: .jsonGraph) } }
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                    .disabled(vm.currentOutline == nil)
                }
                .padding()

                Divider()

                // Outline sections
                if vm.sections.isEmpty {
                    ContentUnavailableView("No Outline Yet", systemImage: "doc.text",
                                          description: Text("Click Generate to create an outline from your knowledge graph."))
                } else {
                    List(vm.sections, id: \.id, selection: $selectedSectionId) { section in
                        HStack {
                            if section.depth > 0 {
                                Rectangle()
                                    .fill(.clear)
                                    .frame(width: CGFloat(section.depth) * 20)
                            }

                            VStack(alignment: .leading) {
                                Text(section.title)
                                    .font(section.depth == 0 ? .headline : .subheadline)

                                if let content = section.content {
                                    Text(content)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }

                            Spacer()

                            if section.gapFlag {
                                Label("Thin", systemImage: "exclamationmark.triangle")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }

                            Text(section.contentSource.rawValue)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Living Outline")
        .task {
            await vm.loadCourses()
        }
    }
}
