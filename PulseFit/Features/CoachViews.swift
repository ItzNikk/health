import SwiftUI
import SwiftData

struct CoachView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \ChatThread.created, order: .reverse) private var threads: [ChatThread]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query private var healthDays: [HealthDay]
    @State private var path: [UUID] = []
    @State private var pendingPrompt: String?
    @State private var settings = false
    @State private var sparklePulse = false

    private var quickPrompts: [(label: String, prompt: String, symbol: String, color: Color)] {
        [
            ("Recovery Check", "How is my recovery right now based on my sleep and recent workouts?", "heart.fill", CardPalette.health.tileColor),
            ("Next Workout", "Suggest my next workout session based on what I trained recently.", "dumbbell.fill", CardPalette.sunset.tileColor),
            ("Plateau Check", "Am I plateauing on any lifts or body weight trends?", "chart.line.uptrend.xyaxis", CardPalette.lavender.tileColor),
            ("Weekly Review", "Give me an honest review of my last 7 days of training and activity.", "calendar", CardPalette.ocean.tileColor)
        ]
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 16) {
                    heroCard
                        .staggeredAppear(index: 0)

                    NavigationLink {
                        ScienceHubView()
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(systemImage: "flask.fill", color: .success, size: 40, symbolScale: 0.5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Protein & Latest Science")
                                    .font(.rowTitle)
                                    .foregroundStyle(Color.ink)
                                Text("Circular protein dial, tips & live PubMed studies")
                                    .font(.caption)
                                    .foregroundStyle(Color.inkSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.inkSecondary)
                        }
                        .colorfulCard(.neutral, cornerRadius: 18, padding: 14)
                    }
                    .buttonStyle(.plain)
                    .staggeredAppear(index: 1)

                    liveInsightsCard
                        .staggeredAppear(index: 2)

                    quickActionsGrid
                        .staggeredAppear(index: 3)

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeading("Conversations", symbol: "bubble.left.and.bubble.right.fill", color: CardPalette.lavender.tileColor)
                        if threads.isEmpty {
                            ContentUnavailableView(
                                "No Chats Yet",
                                systemImage: "sparkles",
                                description: Text("Tap a prompt above or start a new conversation.")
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
                    .staggeredAppear(index: 3)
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
                    ChatView(thread: thread, initialPrompt: pendingPrompt)
                        .onAppear { pendingPrompt = nil }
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
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let current = CoachSettings.current
        let status = current.provider == .onDevice
            ? CoachService.onDeviceStatus
            : (current.consent && !current.model.isEmpty ? (true, "\(current.provider.rawValue) · \(current.model)") : (false, "Set up in Coach Settings"))
        let weekCount = workouts.filter { $0.date > Date.now.addingTimeInterval(-7 * Analytics.day) }.count
        let streak = Analytics.streak(workouts.map(\.date))
        let latestSleep = healthDays.sorted { $0.date > $1.date }.first?.sleepHours ?? 0

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.brand.opacity(0.18))
                        .frame(width: 48, height: 48)
                    Image(systemName: "sparkles")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.brand)
                        .symbolEffect(.pulse, isActive: sparklePulse && !reduceMotion)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("PulseFit Coach")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                    Text("Private analysis grounded in your real training & health data.")
                        .font(.cardDetail)
                        .foregroundStyle(Color.inkSecondary)
                }
            }

            // Live context snapshot pills
            HStack(spacing: 8) {
                contextStat(value: "\(weekCount)", label: "7d workouts")
                contextStat(value: streak > 0 ? "\(streak)d" : "—", label: "Streak")
                contextStat(value: latestSleep > 0 ? "\(latestSleep.clean)h" : "—", label: "Sleep")
            }

            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(status.0 ? Color.success : Color.warning)
                        .frame(width: 7, height: 7)
                    Text(status.1)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: { start() }) {
                    Label("New Chat", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.brand)
                .controlSize(.small)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: shape)
        .overlay(shape.strokeBorder(Color.cardBorder, lineWidth: 0.75))
    }

    private func contextStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.ink)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Color.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.appCanvas.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private var liveInsightsCard: some View {
        let insights = CoachService.quickInsights(context: context)
        if !insights.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading("Live Insights", symbol: "bolt.fill", color: CardPalette.solar.tileColor)
                ForEach(insights.prefix(3), id: \.self) { insight in
                    Button {
                        start(with: "Tell me more about this insight and what I should do next: \(insight)")
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "sparkle")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.warning)
                                .padding(.top, 2)
                                .accessibilityHidden(true)
                            Text(insight)
                                .font(.cardDetail)
                                .foregroundStyle(Color.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.inkSecondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.elevatedSurface.opacity(0.85), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .colorfulCard(.neutral)
        }
    }

    private var quickActionsGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Ask Quickly", symbol: "wand.and.stars", color: CardPalette.ocean.tileColor)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(quickPrompts, id: \.label) { item in
                    Button {
                        start(with: item.prompt)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            IconTile(systemImage: item.symbol, color: item.color, size: 30)
                            Text(item.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.ink)
                                .lineLimit(1)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func start(with prompt: String? = nil) {
        let thread = ChatThread()
        context.insert(thread)
        try? context.save()
        pendingPrompt = prompt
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
    var initialPrompt: String? = nil

    @State private var input = ""
    @State private var didSendInitialPrompt = false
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
        .task {
            if !didSendInitialPrompt, messages.isEmpty, let initialPrompt, !initialPrompt.isEmpty {
                didSendInitialPrompt = true
                send(initialPrompt)
            }
        }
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
    var embedded: Bool = false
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

    @ViewBuilder var body: some View {
        if embedded {
            form
        } else {
            NavigationStack { form }
        }
    }

    private var form: some View {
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
                        if provider != CoachProvider.gemini.rawValue {
                            TextField("Full https endpoint URL", text: $endpoint).keyboardType(.URL)
                        }
                        TextField("Model name", text: $model)
                        SecureField(provider == CoachProvider.gemini.rawValue ? "Google AI Studio API key" : "API key or proxy token", text: $key)
                        Button {
                            testing = true
                            testResult = ""
                            let activeProvider = CoachProvider(rawValue: provider) ?? .openAI
                            let url = activeProvider == .gemini
                                ? CoachService.resolvedGeminiEndpoint(endpoint: endpoint, model: model)
                                : endpoint
                            let m = model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && activeProvider == .gemini
                                ? CoachPreset.gemini.defaultModel
                                : model
                            let k = key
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
                        .disabled(testing || (provider != CoachProvider.gemini.rawValue && endpoint.isEmpty) || model.isEmpty || key.isEmpty)
                        if !testResult.isEmpty {
                            Text(testResult)
                                .font(.note)
                                .foregroundStyle(testResult.hasPrefix("Connected") ? Color.success : Color.critical)
                        }
                    } header: { Text("Your AI Service") } footer: {
                        if provider == CoachProvider.gemini.rawValue {
                            Text("Uses Google's native Gemini API with x-goog-api-key. Create a key at aistudio.google.com/apikey. Model defaults to gemini-3.5-flash-lite.")
                        } else {
                            Text("OpenAI-style endpoints usually end in /v1/chat/completions, Anthropic in /v1/messages. A proxy you control is safer than a raw provider key.")
                        }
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
            .closeButton(isVisible: !embedded)
            .toolbar {
                if !embedded {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { Keychain.save(key); dismiss() }
                    }
                }
            }
            .onAppear {
                key = Keychain.read()
                if provider == CoachProvider.gemini.rawValue && (model.isEmpty || model == "gemini-2.5-flash") {
                    model = CoachPreset.gemini.defaultModel
                    endpoint = CoachPreset.gemini.endpoint
                }
            }
            .onChange(of: key) { _, newValue in
                if embedded { Keychain.save(newValue) }
            }
            .onChange(of: endpoint) { consent = false }
            .onChange(of: provider) { _, newValue in
                consent = false
                testResult = ""
                if newValue == CoachProvider.gemini.rawValue {
                    endpoint = CoachPreset.gemini.endpoint
                    if model.isEmpty || !model.lowercased().contains("gemini") {
                        model = CoachPreset.gemini.defaultModel
                    }
                } else if newValue == CoachProvider.anthropic.rawValue && (endpoint.isEmpty || endpoint.contains("generativelanguage")) {
                    endpoint = CoachPreset.anthropic.endpoint
                    model = CoachPreset.anthropic.defaultModel
                } else if newValue == CoachProvider.openAI.rawValue && (endpoint.isEmpty || endpoint.contains("generativelanguage")) {
                    endpoint = CoachPreset.openAI.endpoint
                    model = CoachPreset.openAI.defaultModel
                }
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
