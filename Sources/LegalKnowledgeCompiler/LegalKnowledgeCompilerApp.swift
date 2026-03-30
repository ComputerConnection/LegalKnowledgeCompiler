import SwiftUI
import LKCCore
import LKCDB
import LKCML
import LKCNet
import LKCGraph
import LKCIngest
import LKCDialog
import LKCOutline

@main
struct LegalKnowledgeCompilerApp: App {
    @State private var container = DependencyContainer()

    var body: some Scene {
        WindowGroup {
            MainNavigationView()
                .environment(container)
                .environment(container.libraryViewModel)
                .environment(container.graphViewModel)
                .environment(container.socraticViewModel)
                .environment(container.outlineViewModel)
                .environment(container.onboardingViewModel)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1200, height: 800)

        Settings {
            SettingsView()
                .environment(container)
        }
    }
}

struct SettingsView: View {
    @Environment(DependencyContainer.self) private var container

    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gear") }
            APISettingsView()
                .tabItem { Label("API", systemImage: "key") }
            ModelSettingsView()
                .tabItem { Label("Models", systemImage: "cpu") }
        }
        .frame(width: 450, height: 300)
    }
}

struct GeneralSettingsView: View {
    var body: some View {
        Form {
            Text("General settings will go here.")
        }
        .padding()
    }
}

struct APISettingsView: View {
    @State private var apiKey: String = ""

    var body: some View {
        Form {
            SecureField("Claude API Key", text: $apiKey)
            Text("Your API key is read from the LKC_CLAUDE_API_KEY environment variable.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Save") {
                // TODO: Save to Keychain
            }
        }
        .padding()
    }
}

struct ModelSettingsView: View {
    var body: some View {
        Form {
            Text("Local model: Llama 3.1 8B (Q4)")
            Text("Embedding model: nomic-embed-text (768d)")
            Text("Model settings will go here.")
        }
        .padding()
    }
}
