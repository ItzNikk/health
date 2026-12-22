import SwiftUI
import SwiftData

struct CoachView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ChatThread.created, order: .reverse) private var threads: [ChatThread]
    @State private var path: [UUID] = []
    @State private var settings = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Button("New conversation", systemImage: "plus.bubble") { start() }.font(.headline)
                }
                Section("History") {
                    if threads.isEmpty { Text("Ask about your progress, plan a routine or review your week.") }
                    ForEach(threads) { thread in
                        NavigationLink(value: thread.id) {
                            VStack(alignment: .leading) {
                                Text(thread.title).lineLimit(1)
                                Text(thread.created.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions { Button("Delete", role: .destructive) { delete(thread) } }
                    }
                }
            }
            .screenStyle()
            .navigationTitle("AI Coach")
            .toolbar { Button("Coach settings", systemImage: "gearshape") { settings = true } }
            .sheet(isPresented: $settings) { CoachSettingsView() }
            .navigationDestination(for: UUID.self) { id in
                if let thread = threads.first(where: { $0.id == id }) { ChatView(thread: thread) }
            }
        }
    }

    private func start() {
        let thread = ChatThread()
        context.insert(thread)
        try? context.save()
        path = [thread.id]
    }

    private func delete(_ thread: ChatThread) {
        for message in context.all(ChatMessage.self) where message.threadID == thread.id { context.delete(message) }
        context.delete(thread)
        try? context.save()
    }
}

struct ChatView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ChatMessage.date) private var allMessages: [ChatMessage]
    let thread: ChatThread
    @State private var input = ""
    @State private var busy = false
    @State private var error = ""
    @State private var preview: String?
    @State private var task: Task<Void, Never>?

    private var messages: [ChatMessage] { allMessages.filter { $0.threadID == thread.id } }
    private let prompts = ["Analyse my weight trend", "Build me a routine for this week", "Am I plateauing?", "How is my recovery?", "Suggest my next goal", "What should I eat today?"]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if messages.isEmpty {
                    ForEach(prompts, id: \.self) { prompt in
                        Button(prompt) { send(prompt) }.buttonStyle(.glass)
                    }
                }
                ForEach(messages) { bubble($0) }
                if busy { ProgressView("Thinking…") }
                if !error.isEmpty {
                    VStack {
                        Text(error).font(.footnote).foregroundStyle(.red)
                        Button("Retry") { run() }.buttonStyle(.bordered)
                    }
                    .card()
                }
            }
            .padding(20)
        }
        .defaultScrollAnchor(.bottom)
        .screenStyle()
        .navigationTitle(thread.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { composer }
        .toolbar {
            Button("Context preview", systemImage: "eye") {
                preview = CoachContext.build(context: context, question: input, shared: CoachSettings.current.shared)
            }
        }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
            NavigationStack {
                ScrollView { Text(preview ?? "").font(.footnote.monospaced()).textSelection(.enabled).padding() }
                    .navigationTitle("Data the coach sees")
            }
        }
        .onDisappear { task?.cancel() }
    }

    private func bubble(_ message: ChatMessage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizedStringKey(message.text)).textSelection(.enabled)
            if !message.usage.isEmpty { Text(message.usage).font(.caption2).foregroundStyle(Theme.secondary) }
        }
        .padding(14)
        .background(message.isUser ? Color.accentColor.opacity(0.18) : Theme.card, in: .rect(cornerRadius: 20))
        .frame(maxWidth: .infinity, alignment: message.isUser ? .trailing : .leading)
    }

    private var composer: some View {
        HStack(alignment: .bottom) {
            TextField("Ask your coach", text: $input, axis: .vertical).lineLimit(1...5).padding(12).glassEffect(.regular, in: .rect(cornerRadius: 22))
            Button("Send", systemImage: "arrow.up") { send(input) }
                .labelStyle(.iconOnly).buttonStyle(.glassProminent).controlSize(.large)
                .disabled(busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func send(_ text: String) {
        guard !busy else { return }
        if messages.isEmpty { thread.title = String(text.prefix(40)) }
        context.insert(ChatMessage(threadID: thread.id, isUser: true, text: text))
        try? context.save()
        input = ""
        run()
    }

    /// Answers the last user message; also used by Retry.
    private func run() {
        let stored = context.all(ChatMessage.self).filter { $0.threadID == thread.id }.sorted { $0.date < $1.date }
        guard let last = stored.last, last.isUser else { return }
        let history = stored.dropLast().map { (isUser: $0.isUser, text: $0.text) }
        let question = last.text
        let id = thread.id
        busy = true
        error = ""
        task = Task {
            do {
                let reply = try await CoachService.reply(to: question, history: history, context: context)
                if !Task.isCancelled {
                    context.insert(ChatMessage(threadID: id, isUser: false, text: reply.text, usage: reply.usage))
                    try? context.save()
                }
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}

struct CoachSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("coachProvider") private var provider = CoachProvider.onDevice.rawValue
    @AppStorage("coachEndpoint") private var endpoint = ""
    @AppStorage("coachModel") private var model = ""
    @AppStorage("coachInstructions") private var instructions = ""
    @AppStorage("coachConsent") private var consent = false
    @AppStorage("coachHidden") private var hidden = ""
    @AppStorage("weeklyReview") private var weekly = false
    @State private var key = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Provider", selection: $provider) { ForEach(CoachProvider.allCases) { Text($0.rawValue).tag($0.rawValue) } }
                if provider != CoachProvider.onDevice.rawValue {
                    Section {
                        TextField("Full https endpoint URL", text: $endpoint).keyboardType(.URL)
                        TextField("Model name", text: $model)
                        SecureField("API key or proxy token", text: $key)
                    } header: { Text("Your AI service") } footer: {
                        Text("OpenAI-style endpoints usually end in /v1/chat/completions, Anthropic in /v1/messages. A proxy you control is safer than a raw provider key.")
                    }
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Section {
                        Toggle("Send my selected health data to this service", isOn: $consent)
                    } footer: { Text("Off by default. Without it nothing is sent.") }
                }
                Section("Data the coach can use") {
                    ForEach(ContextSection.allCases) { section in
                        Toggle(section.rawValue, isOn: Binding(
                            get: { !hidden.split(separator: ",").contains(Substring(section.rawValue)) },
                            set: { on in
                                var set = Set(hidden.split(separator: ",").map(String.init))
                                if on { set.remove(section.rawValue) } else { set.insert(section.rawValue) }
                                hidden = set.sorted().joined(separator: ",")
                            }))
                    }
                }
                Section("Custom instructions") { TextField("Optional", text: $instructions, axis: .vertical) }
                Toggle("Weekly review when I open the app", isOn: $weekly)
            }
            .navigationTitle("Coach settings")
            .toolbar { Button("Done") { Keychain.save(key); dismiss() } }
            .onAppear { key = Keychain.read() }
            // Consent applies to one destination; changing it asks again.
            .onChange(of: endpoint) { consent = false }
            .onChange(of: provider) { consent = false }
        }
    }
}
