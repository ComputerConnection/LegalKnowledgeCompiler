import SwiftUI
import LKCCore

struct OutlineSectionEditor: View {
    @Environment(OutlineViewModel.self) private var vm
    @State private var editableContent: String = ""
    @State private var isEditing: Bool = false

    var body: some View {
        if let section = vm.selectedSection {
            VStack(alignment: .leading, spacing: 12) {
                // Section header
                HStack {
                    Text(section.title)
                        .font(.title2.bold())

                    Spacer()

                    if section.gapFlag {
                        Label("Thin Coverage", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.orange.opacity(0.1))
                            .clipShape(Capsule())
                    }

                    Text(section.contentSource.rawValue.capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                .padding(.top)

                Divider()

                // Content editor
                if isEditing {
                    TextEditor(text: $editableContent)
                        .font(.body.monospaced())
                        .padding(8)
                        .background(.background.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal)

                    HStack {
                        Spacer()
                        Button("Cancel") {
                            isEditing = false
                            editableContent = section.content ?? ""
                        }
                        .buttonStyle(.bordered)

                        Button("Save") {
                            Task {
                                await vm.updateSection(id: section.id, content: editableContent)
                                isEditing = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.horizontal)
                } else {
                    ScrollView {
                        Text(section.content ?? "No content generated yet.")
                            .font(.body)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }

                    HStack {
                        Spacer()
                        Button {
                            editableContent = section.content ?? ""
                            isEditing = true
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }

                        Button {
                            Task { await vm.regenerateSection(id: section.id) }
                        } label: {
                            Label("Regenerate", systemImage: "arrow.clockwise")
                        }
                        .disabled(!container.hasAPIKey)
                    }
                    .padding(.horizontal)
                }

                // Source nodes
                if let sourceNodeIds = section.sourceNodeIds, !sourceNodeIds.isEmpty {
                    Divider()
                    Text("Sources (\(sourceNodeIds.count) nodes)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }

                Spacer()
            }
        } else {
            ContentUnavailableView("Select a Section", systemImage: "doc.text",
                                  description: Text("Choose a section from the outline to view or edit."))
        }
    }

    @Environment(DependencyContainer.self) private var container
}
