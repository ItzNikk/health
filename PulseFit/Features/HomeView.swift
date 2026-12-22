import SwiftUI
import SwiftData

enum DashboardSection: String, CaseIterable, Identifiable {
    case weight, today, activity, streak, week, suggestions
    var id: String { rawValue }

    var title: String {
        switch self {
        case .weight: "Weight and goal"
        case .today: "Water and food"
        case .activity: "Steps, energy, and sleep"
        case .streak: "Streak and consistency"
        case .week: "This week"
        case .suggestions: "Today's suggestions"
        }
    }

    var symbol: String {
        switch self {
        case .weight: "scalemass.fill"
        case .today: "drop.fill"
        case .activity: "figure.walk"
        case .streak: "flame.fill"
        case .week: "calendar.badge.clock"
        case .suggestions: "sparkles"
        }
    }

    var palette: CardPalette {
        switch self {
        case .weight: .indigo
        case .today: .ocean
        case .activity: .mint
        case .streak: .sunset
        case .week: .lavender
        case .suggestions: .solar
        }
    }
}

enum QuickSheet: String, Identifiable {
    case weight, measurement, workout, food, settings, customize
    var id: String { rawValue }
}

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Router.self) private var router
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query private var water: [WaterEntry]
    @Query private var food: [FoodEntry]
    @Query private var healthDays: [HealthDay]

    @State private var sheet: QuickSheet?
    @State private var waterTaps = 0
    @State private var celebration = 0
    @State private var toast: String?
    @State private var heartBeat = false

    private var health: HealthService { .shared }
    private var profile: Profile? { profiles.first }
    private var units: Units { Units(metric: profile?.metric ?? true) }
    private var todayHealth: HealthDay? { healthDays.first { Calendar.current.isDateInToday($0.date) } }
    private var todayWater: Double { water.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.ml } }
    private var todayKcal: Double { food.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.kcal } }
    private var weekWorkouts: [Workout] { workouts.filter { $0.date > Date.now.addingTimeInterval(-7 * Analytics.day) } }
    private var streakDays: Int { Analytics.streak(workouts.map(\.date)) }
    private var sections: [DashboardSection] {
        (profile?.dashboard ?? "").split(separator: ",").compactMap { DashboardSection(rawValue: String($0)) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    GreetingHeroCard(
                        name: profile?.name ?? "",
                        streak: streakDays,
                        steps: todayHealth?.steps ?? 0,
                        stepGoal: profile?.stepGoal ?? 8000,
                        waterMl: todayWater,
                        waterGoalMl: profile?.waterGoalMl ?? 2500,
                        sleepHours: todayHealth?.sleepHours ?? 0,
                        healthSynced: health.enabled && health.lastSync != nil
                    )
                    .staggeredAppear(index: 0)

                    quickActions
                        .staggeredAppear(index: 1)

                    heroRings
                        .staggeredAppear(index: 2)

                    appleHealthCard
                        .staggeredAppear(index: 3)

                    ForEach(Array(sections.enumerated()), id: \.element.id) { index, kind in
                        section(kind)
                            .staggeredAppear(index: index + 4)
                    }

                    linksCard
                        .staggeredAppear(index: sections.count + 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen()
            .navigationTitle("PulseFit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Customize Dashboard", systemImage: "slider.horizontal.3") { sheet = .customize }
                    Button("Settings", systemImage: "gearshape") { sheet = .settings }
                }
            }
            .overlay(alignment: .top) {
                if let toast {
                    StatusPill(text: toast, symbol: "checkmark.circle.fill", color: .success)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.surface, in: .capsule)
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay(CelebrationBurst(trigger: celebration))
            .sheet(item: $sheet) { item in sheetContent(item) }
            .sensoryFeedback(.success, trigger: waterTaps)
            .sensoryFeedback(.success, trigger: celebration)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    heartBeat = true
                }
            }
        }
    }

    // MARK: - Quick Actions (Liquid Glass Navigation/Control Layer)

    private var quickActions: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    action("Weight", "scalemass.fill") { sheet = .weight }
                    action("+250 ml", "drop.fill") { addWater(250) }
                    action("Workout", "figure.run") { sheet = .workout }
                    action("Meal", "fork.knife") { sheet = .food }
                    action("Measure", "ruler.fill") { sheet = .measurement }
                    action("Coach", "sparkles") { router.tab = .coach }
                }
                .padding(.vertical, 2)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func action(_ title: String, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol)
                .font(.cardTitle)
                .frame(minHeight: 40)
        }
        .buttonStyle(.glass)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: - Hero Goal Rings

    private var heroRings: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdaptiveStack(alignment: .leading, spacing: 8) {
                Text("Today's Goals")
                    .font(.sectionTitle)
                    .foregroundStyle(Color.ink)
                Spacer(minLength: 4)
                Text("Tap +250 ml to splash water")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 14) {
                    ringRow("Steps", todayHealth?.steps ?? 0, profile?.stepGoal ?? 0, "figure.walk", CardPalette.mint.tileColor, Color(hex: 0x22C55E), unit: "")
                    ringRow("Water", todayWater, profile?.waterGoalMl ?? 0, "drop.fill", CardPalette.ocean.tileColor, Color(hex: 0x38BDF8), unit: "ml")
                    ringRow("Calories", todayKcal, profile?.calorieGoal ?? 0, "flame.fill", CardPalette.sunset.tileColor, Color(hex: 0xFBBF24), unit: "kcal")
                }
            } else {
                HStack(spacing: 12) {
                    ringColumn("Steps", todayHealth?.steps ?? 0, profile?.stepGoal ?? 0, "figure.walk", CardPalette.mint.tileColor, Color(hex: 0x22C55E))
                    ringColumn("Water", todayWater, profile?.waterGoalMl ?? 0, "drop.fill", CardPalette.ocean.tileColor, Color(hex: 0x38BDF8))
                    ringColumn("Calories", todayKcal, profile?.calorieGoal ?? 0, "flame.fill", CardPalette.sunset.tileColor, Color(hex: 0xFBBF24))
                }
            }
        }
        .colorfulCard(.neutral)
    }

    private func ringColumn(_ title: String, _ value: Double, _ goal: Double, _ symbol: String, _ color: Color, _ secondary: Color) -> some View {
        VStack(spacing: 8) {
            AnimatedRing(progress: goal > 0 ? value / goal : 0, color: color, secondaryColor: secondary, symbol: symbol)
            Text(title)
                .font(.metricCaption)
                .foregroundStyle(Color.ink)
            Text(value > 0 ? value.clean : "0")
                .font(.note)
                .foregroundStyle(Color.inkSecondary)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(value.clean) of \(goal.clean)")
    }

    private func ringRow(_ title: String, _ value: Double, _ goal: Double, _ symbol: String, _ color: Color, _ secondary: Color, unit: String) -> some View {
        HStack(spacing: 14) {
            AnimatedRing(progress: goal > 0 ? value / goal : 0, color: color, secondaryColor: secondary, lineWidth: 8, symbol: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.rowTitle).foregroundStyle(Color.ink)
                Text("\(value.clean) / \(goal.clean)\(unit.isEmpty ? "" : " \(unit)")")
                    .font(.rowSubtitle)
                    .foregroundStyle(Color.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Apple Health Live Card

    private var appleHealthCard: some View {
        NavigationLink {
            HealthHubView()
        } label: {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                IconTile(systemImage: health.syncing ? "arrow.triangle.2.circlepath" : "heart.fill", color: CardPalette.health.tileColor, size: 42, symbolScale: 0.54)
                    .symbolEffect(.pulse, isActive: heartBeat && !reduceMotion && !health.syncing)
                    .symbolEffect(.rotate, isActive: health.syncing && !reduceMotion)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Apple Health")
                        .font(.cardTitle)
                        .foregroundStyle(Color.ink)
                    Text(healthSummaryText)
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                }

                Spacer(minLength: 4)

                if health.enabled {
                    StatusPill(
                        text: health.syncing ? "Syncing" : "Read & Write",
                        symbol: health.syncing ? "arrow.triangle.2.circlepath" : "arrow.up.arrow.down.circle.fill",
                        color: CardPalette.health.accent
                    )
                } else {
                    StatusPill(text: "Connect", symbol: "plus.circle.fill", color: CardPalette.health.accent)
                }
            }
            .colorfulCard(.health)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Apple Health read and write settings and live synced metrics.")
    }

    private var healthSummaryText: String {
        if health.syncing { return "Syncing latest on-device data…" }
        if !health.enabled { return "Tap to read & write weight, water, meals, and workouts on this iPhone." }
        if !health.cache.lastWriteSummary.isEmpty {
            return "\(health.status) · \(health.cache.lastWriteSummary)"
        }
        if let last = health.lastSync {
            return "Last synced \(last.formatted(date: .omitted, time: .shortened)) · \(health.authorizedWriteCount) writes allowed"
        }
        return "Connected · tap to sync and manage permissions"
    }

    // MARK: - Actions

    private func addWater(_ ml: Double) {
        let before = todayWater
        let goal = profile?.waterGoalMl ?? 2500
        context.insert(WaterEntry(ml: ml))
        try? context.save()
        waterTaps += 1
        if goal > 0 && before < goal && before + ml >= goal {
            celebration += 1
            showToast("Water goal reached!")
        } else {
            showToast(health.writes && health.autoWriteWater ? "+\(ml.clean) ml · Saved to Health" : "+\(ml.clean) ml logged")
        }
        GoalEngine.evaluate(context: context)
        Task { await health.writeWater(ml: ml) }
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2.1))
            if toast == text {
                withAnimation(.smooth(duration: 0.25)) { toast = nil }
            }
        }
    }

    // MARK: - Customizable Dashboard Sections

    @ViewBuilder private func section(_ kind: DashboardSection) -> some View {
        switch kind {
        case .weight: weightCard
        case .today:
            let cols = dynamicTypeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 12) {
                StatCard(
                    title: "Water",
                    value: "\((todayWater / 1000).clean) L",
                    detail: "of \(((profile?.waterGoalMl ?? 0) / 1000).clean) L",
                    symbol: "drop.fill",
                    palette: .ocean,
                    badge: (profile?.waterGoalMl ?? 0) > 0 && todayWater >= (profile?.waterGoalMl ?? 0) ? "Goal hit" : nil,
                    badgeSymbol: "checkmark.circle.fill"
                )
                StatCard(
                    title: "Food",
                    value: "\(todayKcal.clean) kcal",
                    detail: "of \((profile?.calorieGoal ?? 0).clean) kcal",
                    symbol: "fork.knife",
                    palette: .coral
                )
            }
        case .activity:
            let extras = health.todayExtras
            let cols = dynamicTypeSize.isAccessibilitySize ? 1 : 2
            VStack(spacing: 12) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 12) {
                    StatCard(
                        title: "Steps",
                        value: dash(todayHealth?.steps),
                        detail: "goal \((profile?.stepGoal ?? 0).clean)",
                        symbol: "figure.walk",
                        palette: .mint
                    )
                    StatCard(
                        title: "Energy Burned",
                        value: dash((todayHealth?.activeKcal ?? 0) + (todayHealth?.restingKcal ?? 0)),
                        detail: "active \(dash(todayHealth?.activeKcal)) kcal",
                        symbol: "flame.fill",
                        palette: .sunset
                    )
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 12) {
                    StatCard(
                        title: "Sleep",
                        value: (todayHealth?.sleepHours ?? 0) > 0 ? "\((todayHealth?.sleepHours ?? 0).clean) h" : "—",
                        detail: "Night ending today",
                        symbol: "bed.double.fill",
                        palette: .lavender
                    )
                    StatCard(
                        title: "Resting HR",
                        value: (todayHealth?.restingHR ?? 0) > 0 ? "\((todayHealth?.restingHR ?? 0).clean) bpm" : "—",
                        detail: extras.hrvMs > 0 ? "HRV \(extras.hrvMs.clean) ms" : "From Apple Health",
                        symbol: "waveform.path.ecg",
                        palette: .health
                    )
                }
            }
        case .streak:
            let cols = dynamicTypeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 12) {
                StatCard(
                    title: "Streak",
                    value: "\(streakDays) days",
                    detail: streakDays > 0 ? "Keep it alive!" : "Start today",
                    symbol: "bolt.fill",
                    palette: .sunset
                )
                StatCard(
                    title: "Consistency",
                    value: "\(Analytics.consistency(workouts.map(\.date), perWeek: profile?.workoutsPerWeek ?? 3))%",
                    detail: "Last 4 weeks",
                    symbol: "checkmark.seal.fill",
                    palette: .mint
                )
            }
        case .week:
            let target = max(profile?.workoutsPerWeek ?? 3, 1)
            let progress = min(Double(weekWorkouts.count) / Double(target), 1)
            let minutes = weekWorkouts.reduce(0) { $0 + $1.minutes }
            let volume = weekWorkouts.reduce(0) { $0 + Analytics.volume($1.exercises) }
            VStack(alignment: .leading, spacing: 12) {
                AdaptiveStack(alignment: .leading, spacing: 10) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        IconTile(systemImage: "calendar.badge.clock", color: CardPalette.lavender.tileColor, size: 30)
                    }
                    Text("This Week")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                    Spacer(minLength: 4)
                    StatusPill(text: "\(weekWorkouts.count)/\(target)", symbol: progress >= 1 ? "checkmark.circle.fill" : "figure.run", color: CardPalette.lavender.accent)
                }
                ProgressView(value: progress)
                    .tint(CardPalette.lavender.tileColor)
                Text("\(minutes.clean) min · \(units.weightText(volume)) total volume")
                    .font(.cardDetail)
                    .foregroundStyle(Color.ink)
                if let last = workouts.first {
                    Text("Latest: \(last.name) · \(last.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .colorfulCard(.lavender)
        case .suggestions:
            VStack(alignment: .leading, spacing: 12) {
                AdaptiveStack(alignment: .leading, spacing: 10) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        IconTile(systemImage: "sparkles", color: CardPalette.solar.tileColor, size: 30)
                    }
                    Text("Today's Focus")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                }
                ForEach(suggestions, id: \.self) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "sparkle")
                            .font(.metricCaption)
                            .foregroundStyle(CardPalette.solar.accent)
                            .padding(.top, 3)
                            .accessibilityHidden(true)
                        Text(item)
                            .font(.cardDetail)
                            .foregroundStyle(Color.ink)
                    }
                }
            }
            .colorfulCard(.solar)
        }
    }

    private func dash(_ value: Double?) -> String {
        guard let value, value > 0 else { return "—" }
        return value.clean
    }

    private var weightCard: some View {
        let trend = Analytics.weightTrend(weights.map { Point(date: $0.date, value: $0.kg) })
        let goal = profile?.goalWeightKg ?? 0
        return AdaptiveStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                AdaptiveStack(alignment: .leading, spacing: 8) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        IconTile(systemImage: "scalemass.fill", color: CardPalette.indigo.tileColor, size: 28)
                    }
                    Text("Weight & Goal")
                        .font(.metricCaption)
                        .foregroundStyle(CardPalette.indigo.accent)
                }
                Text(trend.map { units.weightText($0.current) } ?? "No entries yet")
                    .font(.statNumber)
                    .foregroundStyle(Color.ink)
                    .contentTransition(.numericText())
                if let trend, let previous = trend.previous {
                    let delta = trend.current - previous
                    StatusPill(
                        text: "vs prev \(signed(delta))",
                        symbol: delta <= 0 ? "arrow.down.right" : "arrow.up.right",
                        color: CardPalette.indigo.accent
                    )
                }
                if goal > 0 {
                    Text("Goal \(units.weightText(goal))")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                if trend?.lastIsFluctuation == true {
                    Text("Today sits away from your 7-day average. Usually water or food, not fat.")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            Spacer(minLength: 4)
            if goal > 0, let trend, let start = weights.first?.kg {
                AnimatedRing(
                    progress: Analytics.goalProgress(start: start, current: trend.average7, goal: goal),
                    color: CardPalette.indigo.tileColor,
                    secondaryColor: CardPalette.mint.tileColor,
                    symbol: "target"
                )
            }
        }
        .colorfulCard(.indigo)
    }

    private func signed(_ kg: Double) -> String {
        (kg > 0 ? "+" : "") + units.weightText(kg)
    }

    private var suggestions: [String] {
        var list: [String] = []
        let waterLeft = (profile?.waterGoalMl ?? 0) - todayWater
        if waterLeft > 0 { list.append("\(waterLeft.clean) ml of water left for today's goal.") }
        if weights.last.map({ !Calendar.current.isDateInToday($0.date) }) ?? true {
            list.append("Weigh in under similar conditions to keep your trend accurate.")
        }
        if let sleep = todayHealth?.sleepHours, sleep > 0, sleep < 6 {
            list.append("Short night (\(sleep.clean) h). A lighter session is smart today.")
        }
        if weekWorkouts.count < (profile?.workoutsPerWeek ?? 3) {
            list.append("\((profile?.workoutsPerWeek ?? 3) - weekWorkouts.count) workout(s) left in your weekly target.")
        }
        if list.isEmpty { list.append("You're on track. Rest counts too.") }
        return list
    }

    // MARK: - Explore Links Card

    private var linksCard: some View {
        VStack(spacing: 2) {
            Text("Explore")
                .font(.sectionTitle)
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 6)
            link("Weight History", "chart.line.uptrend.xyaxis", CardPalette.indigo.tileColor) { WeightView() }
            Divider()
            link("Measurements & Photos", "ruler.fill", CardPalette.berry.tileColor) { MeasurementsView() }
            Divider()
            link("Nutrition & Hydration", "fork.knife", CardPalette.coral.tileColor) { NutritionView() }
            Divider()
            link("Goals & Badges", "trophy.fill", CardPalette.solar.tileColor) { GoalsView() }
            Divider()
            link("Apple Health Hub", "heart.fill", CardPalette.health.tileColor) { HealthHubView() }
            Divider()
            link("Timeline & Search", "clock.arrow.circlepath", CardPalette.ocean.tileColor) { HistoryScreen() }
        }
        .colorfulCard(.neutral)
    }

    private func link<Destination: View>(_ title: String, _ symbol: String, _ color: Color, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 12) {
                if !dynamicTypeSize.isAccessibilitySize {
                    IconTile(systemImage: symbol, color: color, size: 30)
                }
                Text(title)
                    .font(.rowTitle)
                    .foregroundStyle(Color.ink)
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
    }

    @ViewBuilder private func sheetContent(_ item: QuickSheet) -> some View {
        switch item {
        case .weight: LogWeightSheet()
        case .measurement: LogMeasurementSheet()
        case .workout: WorkoutEditor(routine: nil)
        case .food: FoodSheet()
        case .settings: SettingsView()
        case .customize: CustomizeView()
        }
    }
}

struct CustomizeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @State private var order: [DashboardSection] = []
    @State private var visible: Set<DashboardSection> = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(order) { item in
                        Toggle(isOn: Binding(
                            get: { visible.contains(item) },
                            set: { on in if on { _ = visible.insert(item) } else { _ = visible.remove(item) } }
                        )) {
                            HStack(spacing: 12) {
                                IconTile(systemImage: item.symbol, color: item.palette.tileColor, size: 28)
                                Text(item.title).font(.rowTitle)
                            }
                        }
                    }
                    .onMove { order.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Drag rows to reorder and toggle which colorful cards appear on Home.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Home")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        profiles.first?.dashboard = order.filter { visible.contains($0) }.map(\.rawValue).joined(separator: ",")
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                let shown = (profiles.first?.dashboard ?? "").split(separator: ",").compactMap { DashboardSection(rawValue: String($0)) }
                visible = Set(shown)
                order = shown + DashboardSection.allCases.filter { !shown.contains($0) }
            }
        }
    }
}
