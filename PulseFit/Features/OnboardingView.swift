import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var step = 0
    @State private var forward = true
    @State private var name = ""
    @State private var sex = "Prefer not to say"
    @State private var birth = Calendar.current.date(byAdding: .year, value: -25, to: .now) ?? .now
    @State private var metric = true
    @State private var height = ""
    @State private var weight = ""
    @State private var goal = ""
    @State private var focus = "Stay fit"
    @State private var activity = "Moderate"
    @State private var equipment = "Full gym"
    @State private var days = 3
    @State private var importing = false
    @State private var message = ""
    @State private var heroBounce = 0
    @State private var healthBusy = false

    private var units: Units { Units(metric: metric) }
    private let titles = ["Welcome", "About You", "Your Body", "Your Goal", "Apple Health"]
    private let stepPalettes: [CardPalette] = [.sunset, .ocean, .mint, .lavender, .health]

    private var canContinue: Bool {
        switch step {
        case 1: !name.trimmingCharacters(in: .whitespaces).isEmpty
        case 2: heightCm > 80 && heightCm < 260 && weightKg > 25 && weightKg < 400
        case 3: goal.isEmpty || (goalKg > 25 && goalKg < 400)
        default: true
        }
    }
    private var heightCm: Double { units.cm(height.number ?? 0) }
    private var weightKg: Double { units.kg(weight.number ?? 0) }
    private var goalKg: Double { units.kg(goal.number ?? 0) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    stepProgress
                    stepContent
                        .id(step)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)
                        ))
                }
                .padding(20)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen(mood: step == 4 ? .golden : .current())
            .navigationTitle(titles[step])
            .navigationBarTitleDisplayMode(.large)
            .safeAreaBar(edge: .bottom) {
                bottomBar
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { restore($0) }
            .sensoryFeedback(.selection, trigger: step)
            .sensoryFeedback(.success, trigger: heroBounce)
            .onAppear { heroBounce += 1 }
        }
    }

    private var stepProgress: some View {
        HStack(spacing: 8) {
            ForEach(0..<titles.count, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? stepPalettes[step].tileColor : Color.cardBorder)
                    .frame(height: 6)
                    .animation(.spring(duration: 0.4, bounce: 0.2), value: step)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step + 1) of \(titles.count)")
    }

    @ViewBuilder private var stepContent: some View {
        switch step {
        case 0:
            VStack(spacing: 16) {
                GreetingHeroCard(
                    name: name,
                    streak: 0,
                    healthSynced: HealthService.shared.enabled
                )

                VStack(alignment: .leading, spacing: 14) {
                    featureRow("heart.fill", CardPalette.health.tileColor, "Two-Way Apple Health", "Read steps, sleep, heart rate, and workouts—and write weight, water, meals, and sessions back.")
                    Divider()
                    featureRow("sparkles", CardPalette.lavender.tileColor, "Private AI Coach", "Runs on-device with Apple Intelligence, or connect your own HTTPS API.")
                    Divider()
                    featureRow("lock.shield.fill", CardPalette.mint.tileColor, "100% On Your iPhone", "No accounts, no ads, no analytics. Export backups anytime.")
                }
                .colorfulCard(.neutral)

                Button {
                    importing = true
                } label: {
                    Label("Restore From Backup", systemImage: "arrow.down.doc.fill")
                        .font(.buttonLabel)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glass)

                if !message.isEmpty {
                    StatusPill(text: message, symbol: "info.circle.fill", color: .info)
                }
            }

        case 1:
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Let's personalize your greetings", systemImage: "hand.wave.fill")
                        .font(.sectionTitle)
                        .foregroundStyle(CardPalette.ocean.accent)
                    TextField("Your name", text: $name)
                        .font(.bodyText)
                        .padding(14)
                        .fieldBackground()
                    DatePicker("Birth date", selection: $birth, in: ...Date.now, displayedComponents: .date)
                    Divider()
                    Picker("Sex", selection: $sex) {
                        ForEach(["Female", "Male", "Prefer not to say"], id: \.self) { Text($0) }
                    }
                    Divider()
                    Picker("Units", selection: $metric) {
                        Text("kg / cm").tag(true)
                        Text("lb / in").tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                .colorfulCard(.ocean)
            }

        case 2:
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Your starting baseline", systemImage: "figure.arms.open")
                        .font(.sectionTitle)
                        .foregroundStyle(CardPalette.mint.accent)
                    NumberRow(title: "Height", text: $height, unit: units.length)
                        .padding(12)
                        .fieldBackground()
                    NumberRow(title: "Current weight", text: $weight, unit: units.weight)
                        .padding(12)
                        .fieldBackground()
                    Text("Used to draw your charts and suggest a daily water target. You can edit these anytime.")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                .colorfulCard(.mint)
            }

        case 3:
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Set your rhythm", systemImage: "target")
                        .font(.sectionTitle)
                        .foregroundStyle(CardPalette.lavender.accent)
                    Picker("Main focus", selection: $focus) {
                        ForEach(["Lose fat", "Build muscle", "Get stronger", "Improve endurance", "Stay fit"], id: \.self) { Text($0) }
                    }
                    Divider()
                    NumberRow(title: "Goal weight (optional)", text: $goal, unit: units.weight)
                    Divider()
                    Picker("Daily activity", selection: $activity) {
                        ForEach(["Low", "Moderate", "High"], id: \.self) { Text($0) }
                    }
                    Divider()
                    Picker("Equipment", selection: $equipment) {
                        ForEach(["Full gym", "Dumbbells", "No equipment"], id: \.self) { Text($0) }
                    }
                    Divider()
                    Stepper("Workouts per week: \(days)", value: $days, in: 1...7)
                }
                .colorfulCard(.lavender)
            }

        default:
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    AdaptiveStack(alignment: .leading, spacing: 12) {
                        IconTile(systemImage: "heart.fill", color: CardPalette.health.tileColor, size: 42, symbolScale: 0.54)
                            .symbolEffect(.bounce, value: heroBounce)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Sync Apple Health")
                                .font(.sectionTitle)
                                .foregroundStyle(Color.ink)
                            BalancedText {
                                Text("Read steps, sleep, heart rate, and workouts. Automatically write weight, water, meals, and workouts you log.")
                                    .font(.cardDetail)
                                    .foregroundStyle(Color.inkSecondary)
                            }
                        }
                    }

                    Button {
                        healthBusy = true
                        Task {
                            let reply = await HealthService.shared.connectAll()
                            if HealthService.shared.enabled {
                                await HealthService.shared.sync(context: context, days: 90)
                            }
                            withAnimation(.smooth(duration: 0.25)) { message = reply }
                            healthBusy = false
                            heroBounce += 1
                        }
                    } label: {
                        Label(
                            healthBusy ? "Connecting…" : HealthService.shared.enabled ? "Apple Health Connected" : "Connect Read & Write",
                            systemImage: HealthService.shared.enabled ? "checkmark.circle.fill" : "heart.text.square.fill"
                        )
                        .font(.buttonLabel)
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(CardPalette.health.tileColor)
                    .disabled(healthBusy)

                    if !message.isEmpty {
                        Text(message)
                            .font(.note)
                            .foregroundStyle(Color.ink)
                    }
                }
                .colorfulCard(.health)

                VStack(alignment: .leading, spacing: 8) {
                    Label("On-Device AI Coach", systemImage: "sparkles")
                        .font(.cardTitle)
                        .foregroundStyle(CardPalette.indigo.accent)
                    Text("Uses Apple Intelligence when your iPhone supports it. You can also connect your own HTTPS API later in Coach settings. Nothing leaves your phone without your consent.")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                .colorfulCard(.indigo)
            }
        }
    }

    private func featureRow(_ symbol: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        AdaptiveStack(alignment: .leading, spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize {
                IconTile(systemImage: symbol, color: color, size: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.rowTitle).foregroundStyle(Color.ink)
                Text(detail).font(.note).foregroundStyle(Color.inkSecondary)
            }
        }
    }

    private var bottomBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                if step > 0 {
                    Button("Back") {
                        forward = false
                        withAnimation(.smooth(duration: 0.3)) {
                            step -= 1
                            message = ""
                        }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
                Spacer()
                Button(step == titles.count - 1 ? "Start PulseFit" : "Continue") {
                    if step == titles.count - 1 {
                        finish()
                    } else {
                        forward = true
                        withAnimation(.smooth(duration: 0.3)) {
                            step += 1
                            message = ""
                        }
                    }
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(!canContinue)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func restore(_ result: Result<URL, Error>) {
        do {
            let count = try Backup.restore(from: result.get(), into: context)
            message = "Restored \(count) records."
        } catch {
            message = error.localizedDescription
        }
    }

    private func finish() {
        let profile = context.profile()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        profile.name = trimmed
        profile.sex = sex
        profile.birthDate = birth
        profile.metric = metric
        profile.heightCm = heightCm
        profile.goalWeightKg = goalKg
        profile.focus = focus
        profile.activityLevel = activity
        profile.equipment = equipment
        profile.workoutsPerWeek = days
        profile.waterGoalMl = (min(max(weightKg * 35, 1500), 4000) / 100).rounded() * 100
        let startWeight = WeightEntry(kg: weightKg, note: "Starting weight")
        let startHeight = MeasurementEntry(type: "Height", value: heightCm)
        context.insert(startWeight)
        context.insert(startHeight)
        profile.onboarded = true
        try? context.save()

        let w = weightKg, h = heightCm
        Task {
            if let uuid = await HealthService.shared.writeWeight(kg: w, date: startWeight.date) {
                startWeight.externalID = uuid
            }
            if let uuid = await HealthService.shared.writeMeasurement(type: "Height", value: h, date: startHeight.date) {
                startHeight.externalID = uuid
            }
            try? context.save()
        }
    }
}
