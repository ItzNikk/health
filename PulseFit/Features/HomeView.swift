import SwiftUI
import SwiftData

enum DashboardSection: String, CaseIterable, Identifiable {
    case weight, today, activity, streak, week, suggestions
    var id: String { rawValue }
    var title: String {
        switch self {
        case .weight: "Weight and goal"
        case .today: "Water and food"
        case .activity: "Steps, energy and sleep"
        case .streak: "Streak and consistency"
        case .week: "This week"
        case .suggestions: "Today's suggestions"
        }
    }
}

enum QuickSheet: String, Identifiable {
    case weight, measurement, workout, food, settings, customize
    var id: String { rawValue }
}

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(Router.self) private var router
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query private var water: [WaterEntry]
    @Query private var food: [FoodEntry]
    @Query private var health: [HealthDay]
    @State private var sheet: QuickSheet?
    @State private var waterTaps = 0

    private var profile: Profile? { profiles.first }
    private var units: Units { Units(metric: profile?.metric ?? true) }
    private var todayHealth: HealthDay? { health.first { Calendar.current.isDateInToday($0.date) } }
    private var todayWater: Double { water.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.ml } }
    private var todayKcal: Double { food.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.kcal } }
    private var weekWorkouts: [Workout] { workouts.filter { $0.date > Date.now.addingTimeInterval(-7 * Analytics.day) } }
    private var sections: [DashboardSection] {
        (profile?.dashboard ?? "").split(separator: ",").compactMap { DashboardSection(rawValue: String($0)) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    quickActions
                    ForEach(sections) { section($0) }
                    links
                }
                .padding(20)
            }
            .screenStyle()
            .navigationTitle("Hi, \(profile?.name ?? "there")")
            .toolbar {
                Button("Customise", systemImage: "slider.horizontal.3") { sheet = .customize }
                Button("Settings", systemImage: "gearshape") { sheet = .settings }
            }
            .sheet(item: $sheet) { item in sheetContent(item) }
            .sensoryFeedback(.success, trigger: waterTaps)
        }
    }

    /// Today at a glance: three goal rings.
    private var hero: some View {
        HStack {
            ring("Steps", todayHealth?.steps ?? 0, profile?.stepGoal ?? 0, .accentColor)
            ring("Water", todayWater, profile?.waterGoalMl ?? 0, Theme.blue)
            ring("Calories", todayKcal, profile?.calorieGoal ?? 0, Theme.green)
        }
        .card()
    }

    private func ring(_ title: String, _ value: Double, _ goal: Double, _ color: Color) -> some View {
        VStack(spacing: 10) {
            ProgressRing(progress: goal > 0 ? value / goal : 0, color: color)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var quickActions: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    action("Weight", "scalemass") { sheet = .weight }
                    action("+250 ml", "drop.fill") { addWater(250) }
                    action("Workout", "figure.run") { sheet = .workout }
                    action("Meal", "fork.knife") { sheet = .food }
                    action("Measure", "ruler") { sheet = .measurement }
                    action("Coach", "sparkles") { router.tab = .coach }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func action(_ title: String, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: run).buttonStyle(.glass).controlSize(.large)
    }

    private func addWater(_ ml: Double) {
        context.insert(WaterEntry(ml: ml))
        try? context.save()
        waterTaps += 1
        Task { await HealthService.shared.writeWater(ml: ml) }
    }

    @ViewBuilder private func section(_ kind: DashboardSection) -> some View {
        switch kind {
        case .weight: weightCard
        case .today:
            HStack(spacing: 12) {
                StatTile(title: "Water", value: "\((todayWater / 1000).clean) L", detail: "of \(((profile?.waterGoalMl ?? 0) / 1000).clean) L", symbol: "drop.fill", color: Theme.blue)
                StatTile(title: "Food", value: todayKcal.clean, detail: "of \((profile?.calorieGoal ?? 0).clean) kcal", symbol: "fork.knife", color: Theme.warm)
            }
        case .activity:
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    StatTile(title: "Steps", value: dash(todayHealth?.steps), detail: "goal \((profile?.stepGoal ?? 0).clean)", symbol: "figure.walk")
                    StatTile(title: "Energy burned", value: dash((todayHealth?.activeKcal ?? 0) + (todayHealth?.restingKcal ?? 0)), detail: "active \(dash(todayHealth?.activeKcal)) kcal", symbol: "flame.fill", color: Theme.warm)
                }
                StatTile(title: "Sleep", value: (todayHealth?.sleepHours ?? 0) > 0 ? "\((todayHealth?.sleepHours ?? 0).clean) h" : "—", detail: "Night ending today", symbol: "bed.double.fill", color: Theme.violet)
            }
        case .streak:
            HStack(spacing: 12) {
                StatTile(title: "Streak", value: "\(Analytics.streak(workouts.map(\.date))) days", symbol: "bolt.fill", color: Theme.warm)
                StatTile(title: "Consistency", value: "\(Analytics.consistency(workouts.map(\.date), perWeek: profile?.workoutsPerWeek ?? 3))%", detail: "last 4 weeks", symbol: "checkmark.seal.fill")
            }
        case .week:
            VStack(alignment: .leading, spacing: 8) {
                Text("This week").font(Theme.title)
                Text("\(weekWorkouts.count) of \(profile?.workoutsPerWeek ?? 3) workouts · \(weekWorkouts.reduce(0) { $0 + $1.minutes }.clean) min · \(units.weightText(weekWorkouts.reduce(0) { $0 + Analytics.volume($1.exercises) })) volume")
                if let last = workouts.first {
                    Text("Latest: \(last.name), \(last.date.formatted(date: .abbreviated, time: .omitted))").font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
            .card()
        case .suggestions:
            VStack(alignment: .leading, spacing: 10) {
                Text("Today").font(Theme.title)
                ForEach(suggestions, id: \.self) { Label($0, systemImage: "leaf") }
            }
            .card()
        }
    }

    private func dash(_ value: Double?) -> String {
        guard let value, value > 0 else { return "—" }
        return value.clean
    }

    private var weightCard: some View {
        let trend = Analytics.weightTrend(weights.map { Point(date: $0.date, value: $0.kg) })
        let goal = profile?.goalWeightKg ?? 0
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Weight", systemImage: "scalemass").font(.caption.weight(.semibold))
                Text(trend.map { units.weightText($0.current) } ?? "No entries").font(Theme.number)
                if let trend, let previous = trend.previous {
                    Text("Previous \(units.weightText(previous)), change \(signed(trend.current - previous))").font(.caption)
                }
                if goal > 0 { Text("Goal \(units.weightText(goal))").font(.caption) }
                if trend?.lastIsFluctuation == true {
                    Text("Today is away from your 7-day average. That is usually water or food, not a real change.").font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            Spacer()
            if goal > 0, let trend, let start = weights.first?.kg {
                ProgressRing(progress: Analytics.goalProgress(start: start, current: trend.average7, goal: goal), color: Theme.green)
            }
        }
        .card()
    }

    private func signed(_ kg: Double) -> String {
        (kg > 0 ? "+" : "") + units.weightText(kg)
    }

    private var suggestions: [String] {
        var list: [String] = []
        let waterLeft = (profile?.waterGoalMl ?? 0) - todayWater
        if waterLeft > 0 { list.append("\(waterLeft.clean) ml of water left for today's goal.") }
        if weights.last.map({ !Calendar.current.isDateInToday($0.date) }) ?? true { list.append("Weigh in under similar conditions to keep your trend accurate.") }
        if let sleep = todayHealth?.sleepHours, sleep > 0, sleep < 6 { list.append("Short night. A lighter session is reasonable today.") }
        if weekWorkouts.count < (profile?.workoutsPerWeek ?? 3) { list.append("\((profile?.workoutsPerWeek ?? 3) - weekWorkouts.count) workout(s) left in your weekly target.") }
        if list.isEmpty { list.append("You're on track. Rest counts too.") }
        return list
    }

    private var links: some View {
        VStack(spacing: 0) {
            link("Weight history", "chart.line.uptrend.xyaxis") { WeightView() }
            link("Body measurements and photos", "ruler") { MeasurementsView() }
            link("Nutrition and hydration", "fork.knife") { NutritionView() }
            link("Goals and badges", "trophy") { GoalsView() }
            link("Timeline and search", "clock.arrow.circlepath") { HistoryScreen() }
        }
        .card()
    }

    private func link<Destination: View>(_ title: String, _ symbol: String, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.secondary)
            }
            .frame(minHeight: 48)
        }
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
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @State private var order: [DashboardSection] = []
    @State private var visible: Set<DashboardSection> = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(order) { item in
                    Toggle(item.title, isOn: Binding(
                        get: { visible.contains(item) },
                        set: { on in if on { _ = visible.insert(item) } else { _ = visible.remove(item) } }))
                }
                .onMove { order.move(fromOffsets: $0, toOffset: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Dashboard")
            .toolbar {
                Button("Done") {
                    profiles.first?.dashboard = order.filter { visible.contains($0) }.map(\.rawValue).joined(separator: ",")
                    dismiss()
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
