import SwiftUI
import LKCOutline

struct ExportSheet: View {
    @Environment(OutlineViewModel.self) private var vm
    @Environment(\.dismiss) private var dismiss
    @State private var selectedFormat: ExportFormat = .markdown

    var body: some View {
        VStack(spacing: 20) {
            Text("Export Outline")
                .font(.title2.bold())

            VStack(alignment: .leading, spacing: 12) {
                FormatOption(title: "Markdown", subtitle: "Plain text, editable anywhere",
                           icon: "doc.text", format: .markdown, selected: $selectedFormat)
                FormatOption(title: "Word Document", subtitle: "Compatible with Microsoft Word",
                           icon: "doc.richtext", format: .docx, selected: $selectedFormat)
                FormatOption(title: "PDF", subtitle: "Print-ready format",
                           icon: "doc.fill", format: .pdf, selected: $selectedFormat)
                FormatOption(title: "Graph Data (JSON)", subtitle: "Full knowledge graph for data portability",
                           icon: "curlybraces", format: .jsonGraph, selected: $selectedFormat)
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)

                Button("Export") {
                    Task {
                        await vm.export(format: selectedFormat)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 400)
    }
}

struct FormatOption: View {
    let title: String
    let subtitle: String
    let icon: String
    let format: ExportFormat
    @Binding var selected: ExportFormat

    var isSelected: Bool {
        // Compare by checking the format cases
        switch (format, selected) {
        case (.markdown, .markdown), (.docx, .docx), (.pdf, .pdf), (.jsonGraph, .jsonGraph):
            return true
        default:
            return false
        }
    }

    var body: some View {
        Button {
            selected = format
        } label: {
            HStack {
                Image(systemName: icon)
                    .frame(width: 24)
                VStack(alignment: .leading) {
                    Text(title).font(.subheadline.bold())
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.accent)
                }
            }
            .padding(8)
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}
