import SwiftUI
import LKCCore

struct SocraticView: View {
    @Environment(SocraticViewModel.self) private var vm
    @Environment(DependencyContainer.self) private var container
    @State private var inputText: String = ""
    @State private var selectedConversationId: String?

    var body: some View {
        HSplitView {
            // Conversation list
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Conversations")
                        .font(.headline)
                    Spacer()
                    Button {
                        selectedConversationId = nil
                        vm.startNewConversation()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.plain)
                }
                .padding()

                Divider()

                List(vm.conversations, id: \.id, selection: $selectedConversationId) { conversation in
                    VStack(alignment: .leading) {
                        Text(conversation.title ?? "New Conversation")
                            .font(.subheadline)
                            .lineLimit(1)
                        Text(conversation.updatedAt, style: .relative)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
                .onChange(of: selectedConversationId) { _, newId in
                    if let newId {
                        Task { await vm.selectConversation(id: newId) }
                    }
                }
            }
            .frame(width: 220)

            // Chat area
            VStack(spacing: 0) {
                if !container.hasAPIKey {
                    apiKeyRequiredView
                } else {
                    // Messages
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 16) {
                                ForEach(vm.messages, id: \.id) { message in
                                    MessageBubble(message: message)
                                        .id(message.id)
                                }

                                if vm.isStreaming {
                                    HStack(alignment: .top) {
                                        ProgressView()
                                            .scaleEffect(0.7)
                                        Text(vm.streamingText)
                                            .font(.body)
                                            .textSelection(.enabled)
                                    }
                                    .padding()
                                    .id("streaming")
                                }
                            }
                            .padding()
                        }
                        .onChange(of: vm.messages.count) { _, _ in
                            if let lastId = vm.messages.last?.id {
                                proxy.scrollTo(lastId, anchor: .bottom)
                            }
                        }
                        .onChange(of: vm.streamingText) { _, _ in
                            proxy.scrollTo("streaming", anchor: .bottom)
                        }
                    }

                    Divider()

                    // Input
                    HStack(spacing: 8) {
                        TextField("Ask about your materials...", text: $inputText, axis: .vertical)
                            .textFieldStyle(.plain)
                            .lineLimit(1...5)
                            .onSubmit { sendMessage() }

                        Button {
                            sendMessage()
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty || vm.isStreaming)
                    }
                    .padding()
                }
            }
        }
        .navigationTitle("Think With Me")
        .task {
            await vm.loadConversations()
        }
    }

    private var apiKeyRequiredView: some View {
        ContentUnavailableView {
            Label("API Key Required", systemImage: "key")
        } description: {
            Text("Socratic dialogue requires a Claude API key.\nSet it in Settings > API.")
        } actions: {
            Button("Open Settings") {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
        }
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        inputText = ""
        Task {
            await vm.ask(question: text)
        }
    }
}

struct MessageBubble: View {
    let message: Message

    var body: some View {
        HStack {
            if message.role == .user { Spacer() }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                Text(message.content)
                    .font(.body)
                    .textSelection(.enabled)

                if let citations = message.citations, !citations.isEmpty {
                    HStack {
                        ForEach(citations, id: \.index) { citation in
                            Button("[\(citation.index)]") {
                                // TODO: Navigate to source document
                            }
                            .font(.caption)
                            .buttonStyle(.plain)
                            .foregroundStyle(.accent)
                            .help(citation.documentTitle)
                        }
                    }
                }
            }
            .padding(12)
            .background(message.role == .user ? Color.accentColor.opacity(0.1) : Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: 600, alignment: message.role == .user ? .trailing : .leading)

            if message.role == .assistant { Spacer() }
        }
    }
}
