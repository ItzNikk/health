import SwiftUI
import SwiftData

struct CoachView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \ChatThread.created, order: .reverse) private var threads: [ChatThread]
    @State private var path: [UUID] = []
    @State private var settings = false
    @State private var sparklePulse = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 16) {
                    heroCard
                        .staggeredAppear(index: 0)

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeading("Conversations", symbol: "bubble.left.and.bubble.right.fill", color: CardPalette.lavender.tileColor)
                        if threads.isEmpty {
                            ContentUnavailableView(
                                "No Chats Yet",
                                systemImage: "sparkles",
                                description: Text("Start a conversation to review your trends, build routines, or analyze recovery.")
                            )
                        } else {
                            ForEach(threads) { thread in
                                HStack(spacing: 10) {
                                    NavigationLink(value: thread.id) {
                                        HStack(spacing: 12) {
                                            IconTile(systemImage: "sparkles", color: CardPalette.lavender.tileColor, size: 32)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(thread.title)
                                                    .font(.rowTitle)
                                                    .foregroundStyle(Color.ink)
                                                    .lineLimit(1)
                                                Text(thread.created, format: .dateTime.month(.abbreviated).day().year())
                                                    .font(.note)
                                                    .foregroundStyle(Color.inkSecondary)
                                            }
                                            Spacer(minLength: 4)
                                            Image(systemName: "chevron.right")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(Color.inkSecondary)
                                                .accessibilityHidden(true)
                                        }
                                        .frame(minHeight: 48)
                                        .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)

                                    Button(role: .destructive) {
                                        delete(thread)
                                    } label: {
                                        Image(systemName: "trash").frame(width: 44, height: 44).contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Color.critical)
                                    .accessibilityLabel("Delete conversation")
                                }
                                if thread.id != threads.last?.id { Divider() }
                            }
                        }
                    }
                    .colorfulCard(.neutral)
                    .staggeredAppear(index: 1)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen()
            .navigationTitle("AI Coach")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Coach Settings", systemImage: "gearshape") { settings = true }
                }
            }
            .sheet(isPresented: $settings) { CoachSettingsView() }
            .navigationDestination(for: UUID.self) { id in
                if let thread = threads.first(where: { $0.id == id }) {
                    ChatView(thread: thread)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                    sparklePulse = true
                }
            }
        }
    }

    private var heroCard: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        let current = CoachSettings.current
        let status = current.provider == .onDevice
            ? CoachService.onDeviceStatus
            : (current.consent && !current.model.isEmpty ? (true, "\(current.provider.rawValue) · \(current.model)") : (false, "Finish setup in Coach Settings"))
        return VStack(alignment: .leading, spacing: 14) {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.symbolHero)
                    .foregroundStyle(.white)
                    .symbolEffect(.pulse, isActive: sparklePulse && !reduceMotion)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your Private Coach")
                        .font(.detailTitle)
                        .foregroundStyle(.white)
                    Text("Grounded only in your logged workouts, weight, and Apple Health trends.")
                        .font(.cardDetail)
                        .foregroundStyle(Color.white.opacity(0.92))
                }
            }
            HStack(spacing: 6) {
                Image(systemName: status.0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.caption2)
                Text(status.1)
                    .font(.badge)
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.22), in: .capsule)

            Button(action: start) {
                Label("New Conversation", systemImage: "plus.bubble.fill")
                    .font(.buttonLabel)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(Color(hex: 0x4C1D95))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x4F46E5), Color(hex: 0x7C3AED), Color(hex: 0xEC4899)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
        .shadow(color: Color(hex: 0x6D28D9).opacity(0.26), radius: 16, x: 0, y: 8)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \ChatMessage.date) private var allMessages: [ChatMessage]
    let thread: ChatThread

    @State private var input = ""
    @State private var busy = false
    @State private var error = ""
    @State private var preview: String?
    @State private var task: Task<Void, Never>?
    @State private var position = ScrollPosition()
    @State private var isAwayFromBottom = false
    @FocusState private var isComposerFocused: Bool
    @ScaledMetric(relativeTo: .body) private var scaledButtonSize: CGFloat = 42

    private var sendSize: CGFloat { min(scaledButtonSize, 52) }
    private var messages: [ChatMessage] { allMessages.filter { $0.threadID == thread.id } }
    private let prompts: [(text: String, palette: CardPalette, symbol: String)] = [
        ("Analyse my weight trend", .ocean, "scalemass.fill"),
        ("Build me a routine for this week", .sunset, "dumbbell.fill"),
        ("Am I plateauing?", .lavender, "equal.circle.fill"),
        ("How is my recovery?", .health, "heart.fill"),
        ("Suggest my next goal", .mint, "target"),
        ("What should I eat today?", .coral, "fork.knife")
    ]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if messages.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Quick Prompts")
                            .font(.sectionLabel)
                            .foregroundStyle(Color.inkSecondary)
                            .padding(.top, 8)
                        ForEach(Array(prompts.enumerated()), id: \.element.text) { index, prompt in
                            Button {
                                send(prompt.text)
                            } label: {
                                HStack(spacing: 10) {
                                    IconTile(systemImage: prompt.symbol, color: prompt.palette.tileColor, size: 28)
                                    Text(prompt.text)
                                        .font(.rowTitle)
                                        .foregroundStyle(Color.ink)
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(prompt.palette.accent)
                                        .accessibilityHidden(true)
                                }
                                .colorfulCard(prompt.palette, cornerRadius: 18, padding: 12)
                            }
                            .buttonStyle(.plain)
                            .staggeredAppear(index: index)
                        }
                    }
                }
                ForEach(messages) { message in
                    bubble(message)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if !busy, let last = messages.last, !last.isUser {
                    followUpChips
                }
                if busy {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(CardPalette.lavender.tileColor)
                            .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                        Text("Thinking…")
                            .font(.cardDetail)
                            .foregroundStyle(Color.inkSecondary)
                        Spacer()
                    }
                    .colorfulCard(.neutral, cornerRadius: 20, padding: 14)
                    .frame(maxWidth: 260, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !error.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Couldn't Reply", systemImage: "exclamationmark.triangle.fill")
                            .font(.rowTitle)
                            .foregroundStyle(Color.critical)
                        Text(error).font(.note).foregroundStyle(Color.ink)
                        Button("Retry", action: run)
                            .buttonStyle(.borderedProminent)
                    }
                    .colorfulCard(.neutral, cornerRadius: 20, padding: 14)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .defaultScrollAnchor(.bottom)
        .scrollPosition($position)
        .scrollDismissesKeyboard(.never)
        .simultaneousGesture(TapGesture().onEnded { isComposerFocused = false })
        .onScrollGeometryChange(for: Bool.self) { geometry in
            let maxOffset = geometry.contentSize.height - geometry.containerSize.height - geometry.contentInsets.top
            return maxOffset - geometry.contentOffset.y > 80
        } action: { _, away in
            withAnimation(.smooth(duration: 0.2)) { isAwayFromBottom = away }
        }
        .overlay(alignment: .bottomTrailing) {
            if isAwayFromBottom && !messages.isEmpty {
                Button {
                    withAnimation(.smooth(duration: 0.25)) {
                        position.scrollTo(edge: .bottom)
                    }
                } label: {
                    GlassCircleLabel(systemImage: "chevron.down", size: 44)
                }
                .tint(.primary)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Scroll to Bottom")
                .padding(.trailing, 16)
                .padding(.bottom, 10)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .safeAreaBar(edge: .bottom) { composer }
        .navigationTitle(thread.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Context Preview", systemImage: "eye") {
                    preview = CoachContext.build(context: context, question: input, shared: CoachSettings.current.shared)
                }
            }
        }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
            NavigationStack {
                ScrollView {
                    Text(preview ?? "")
                        .font(.identifier)
                        .textSelection(.enabled)
                        .padding()
                }
                .navigationTitle("Data the Coach Sees")
                .closeButton()
            }
        }
        .onDisappear { task?.cancel() }
    }

    private var followUpChips: some View {
        let items = [
            "Turn this into a plan",
            "Check my protein vs goal",
            "What should I focus on tomorrow?"
        ]
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { label in
                    Button(label) { send(label) }
                        .font(.metricCaption)
                        .buttonStyle(.glass)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func bubble(_ message: ChatMessage) -> some View {
        let parsed = CoachRoutine.split(message.text)
        let rendered = (try? AttributedString(
            markdown: parsed.text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(parsed.text)

        return VStack(alignment: .leading, spacing: 6) {
            Text(rendered)
                .font(.bodyText)
                .foregroundStyle(message.isUser ? Color.onOwnContent : Color.ink)
                .textSelection(.enabled)
            ForEach(Array(parsed.routines.enumerated()), id: \.offset) { _, routine in
                RoutineSuggestion(routine: routine)
            }
            HStack(spacing: 10) {
                if !message.usage.isEmpty {
                    Text(message.usage)
                        .font(.note)
                        .foregroundStyle(message.isUser ? Color.onOwnContent.opacity(0.75) : Color.inkSecondary)
                }
                Spacer(minLength: 0)
                if !message.isUser {
                    Button {
                        UIPasteboard.general.string = message.text
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .labelStyle(.iconOnly)
                            .font(.caption)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy reply")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: 520, alignment: .leading)
        .background(
            message.isUser ? Color.ownContent : Color.surface,
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(message.isUser ? Color.clear : Color.cardBorder, lineWidth: 1)
        )
        .contextMenu {
            Button("Copy Message", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = message.text
            }
            if !message.isUser && message.id == messages.last?.id && !busy {
                Button("Regenerate", systemImage: "arrow.clockwise") {
                    context.delete(message)
                    try? context.save()
                    run()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isUser ? .trailing : .leading)
    }

    /// Liquid Glass composer with a SOLID Send circle inside (never glass on glass).
    private var composer: some View {
        let canSend = !busy && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return GlassEffectContainer(spacing: 10) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Ask your coach", text: $input, axis: .vertical)
                    .font(.bodyText)
                    .lineLimit(1...5)
                    .focused($isComposerFocused)
                    .padding(.leading, 14)
                    .padding(.vertical, 10)

                Button {
                    send(input)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.symbolEmphasized)
                        .foregroundStyle(canSend ? Color.onOwnContent : Color.inkSecondary)
                        .frame(width: sendSize, height: sendSize)
                        .background(canSend ? Color.ownContent : Color.fieldFill, in: .circle)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .accessibilityLabel("Send Message")
                .padding(4)
            }
            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func send(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !clean.isEmpty else { return }
        if messages.isEmpty { thread.title = String(clean.prefix(40)) }
        withAnimation(.smooth(duration: 0.25)) {
            context.insert(ChatMessage(threadID: thread.id, isUser: true, text: clean))
        }
        try? context.save()
        input = ""
        withAnimation(.smooth(duration: 0.25)) {
            position.scrollTo(edge: .bottom)
        }
        run()
    }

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
                    withAnimation(.smooth(duration: 0.25)) {
                        context.insert(ChatMessage(threadID: id, isUser: false, text: reply.text, usage: reply.usage))
                    }
                    try? context.save()
                    withAnimation(.smooth(duration: 0.25)) {
                        position.scrollTo(edge: .bottom)
                    }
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
    @State private var testResult = ""
    @State private var testing = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Provider") {
                    Picker("Provider", selection: $provider) {
                        ForEach(CoachProvider.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    if provider == CoachProvider.onDevice.rawValue {
                        let status = CoachService.onDeviceStatus
                        Label(status.summary, systemImage: status.available ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.note)
                            .foregroundStyle(status.available ? Color.success : Color.warning)
                    }
                }
                if provider != CoachProvider.onDevice.rawValue {
                    Section("Quick Presets") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(CoachPreset.allCases) { preset in
                                    Button(preset.rawValue) {
                                        provider = preset.provider.rawValue
                                        endpoint = preset.endpoint
                                        model = preset.defaultModel
                                        testResult = ""
                                    }
                                    .font(.metricCaption)
                                    .buttonStyle(.bordered)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .scrollIndicators(.hidden)
                    }
                    Section {
                        TextField("Full https endpoint URL", text: $endpoint).keyboardType(.URL)
                        TextField("Model name", text: $model)
                        SecureField("API key or proxy token", text: $key)
                        Button {
                            testing = true
                            testResult = ""
                            let activeProvider = CoachProvider(rawValue: provider) ?? .openAI
                            let url = endpoint, m = model, k = key
                            Task {
                                let res = await CoachService.testConnection(provider: activeProvider, endpoint: url, model: m, key: k)
                                switch res {
                                case .success(let ok): testResult = ok
                                case .failure(let err): testResult = err.localizedDescription
                                }
                                testing = false
                            }
                        } label: {
                            Label(testing ? "Testing…" : "Test Connection", systemImage: "antenna.radiowaves.left.and.right")
                        }
                        .disabled(testing || endpoint.isEmpty || model.isEmpty || key.isEmpty)
                        if !testResult.isEmpty {
                            Text(testResult)
                                .font(.note)
                                .foregroundStyle(testResult.hasPrefix("Connected") ? Color.success : Color.critical)
                        }
                    } header: { Text("Your AI Service") } footer: {
                        Text("OpenAI-style endpoints usually end in /v1/chat/completions, Anthropic in /v1/messages. A proxy you control is safer than a raw provider key.")
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    Section {
                        Toggle("Send selected health data to this service", isOn: $consent)
                    } footer: {
                        Text("Off by default. Without it nothing leaves your iPhone.")
                    }
                }
                Section("Data the Coach Can Use") {
                    ForEach(ContextSection.allCases) { section in
                        Toggle(section.rawValue, isOn: Binding(
                            get: { !hidden.split(separator: ",").contains(Substring(section.rawValue)) },
                            set: { on in
                                var set = Set(hidden.split(separator: ",").map(String.init))
                                if on { set.remove(section.rawValue) } else { set.insert(section.rawValue) }
                                hidden = set.sorted().joined(separator: ",")
                            }
                        ))
                    }
                }
                Section("Custom Instructions") {
                    TextField("Optional coaching style", text: $instructions, axis: .vertical)
                }
                Section {
                    Toggle("Weekly review when I open the app", isOn: $weekly)
                }
            }
            .navigationTitle("Coach Settings")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { Keychain.save(key); dismiss() }
                }
            }
            .onAppear { key = Keychain.read() }
            .onChange(of: endpoint) { consent = false }
            .onChange(of: provider) { consent = false }
        }
    }
}

private struct RoutineSuggestion: View {
    @Environment(\.modelContext) private var context
    let routine: CoachRoutine
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(routine.name).font(.rowTitle)
            ForEach(Array(routine.exercises.enumerated()), id: \.offset) { _, item in
                Text("\(item.sets ?? 3) × \(item.reps ?? 10)  \(item.name)").font(.note)
            }
            Button(saved ? "Saved to Routines" : "Save Routine", systemImage: saved ? "checkmark" : "plus") {
                context.insert(Routine(name: routine.name, exercises: routine.logs))
                try? context.save()
                saved = true
            }
            .buttonStyle(.borderedProminent)
            .disabled(saved)
        }
    }
}
