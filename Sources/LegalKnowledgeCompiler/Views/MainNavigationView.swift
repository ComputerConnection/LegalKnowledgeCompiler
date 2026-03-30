import SwiftUI
import LKCCore

struct MainNavigationView: View {
    @Environment(DependencyContainer.self) private var container
    @Environment(OnboardingViewModel.self) private var onboardingVM
    @State private var selectedSection: NavigationSection? = .library
    @State private var selectedItemId: String?

    enum NavigationSection: String, CaseIterable, Identifiable {
        case library = "Library"
        case graph = "Knowledge Graph"
        case socratic = "Think With Me"
        case outlines = "Outlines"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .library: return "books.vertical"
            case .graph: return "point.3.connected.trianglepath.dotted"
            case .socratic: return "bubble.left.and.bubble.right"
            case .outlines: return "doc.text"
            }
        }
    }

    var body: some View {
        if !container.isOnboardingComplete {
            OnboardingView()
        } else {
            NavigationSplitView {
                // Sidebar
                List(NavigationSection.allCases, selection: $selectedSection) { section in
                    Label(section.rawValue, systemImage: section.icon)
                        .tag(section)
                }
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 250)
                .navigationTitle("LKC")
            } content: {
                // Content list
                switch selectedSection {
                case .library:
                    LibraryView(selectedItemId: $selectedItemId)
                case .graph:
                    GraphExplorerView(selectedNodeId: $selectedItemId)
                case .socratic:
                    SocraticView()
                case .outlines:
                    OutlineView()
                case .none:
                    ContentUnavailableView("Select a section", systemImage: "sidebar.left")
                }
            } detail: {
                // Detail pane
                switch selectedSection {
                case .library:
                    if let itemId = selectedItemId {
                        DocumentDetailView(documentId: itemId)
                    } else {
                        ContentUnavailableView("Select a document", systemImage: "doc")
                    }
                case .graph:
                    if let nodeId = selectedItemId {
                        NodeDetailView(nodeId: nodeId)
                    } else {
                        ContentUnavailableView("Select a node", systemImage: "circle.dotted")
                    }
                case .socratic:
                    CitationView()
                case .outlines:
                    OutlineSectionEditor()
                case .none:
                    ContentUnavailableView("Select a section", systemImage: "sidebar.left")
                }
            }
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    SearchBar()
                }
                ToolbarItem(placement: .automatic) {
                    Button {
                        // TODO: Import files
                    } label: {
                        Label("Import", systemImage: "plus.circle")
                    }
                }
            }
        }
    }
}
