import SwiftUI
import SwiftData

enum GoalEngine {
    static func progress(_ goal: Goal, context: ModelContext) -> Double {
        switch goal.kind {
        case "weight":
            let points = context.all(WeightEntry.self).map { Point(date: $0.date, value: $0.kg) }
            guard let trend = Analytics.weightTrend(points),
                  let start = points.sorted(by: { $0.date < $1.date }).last(where: { $0.date <= goal.created })?.value else { return 0 }
            return Analytics.goalProgress(start: start, current: trend.current, goal: goal.target)
        case "strength":
            let best = context.all(Workout.self).flatMap(\.exercises)
                .filter { $0.name.localizedCaseInsensitiveCompare(goal.exercise) == .orderedSame }
                .flatMap(\.sets).filter(\.done).map(\.kg).max() ?? 0
            return best / max(goal.target, 1)
        case "frequency":
            let week = Date.now.addingTimeInterval(-7 * Analytics.day)
            return Double(context.all(Workout.self).filter { $0.date > week }.count) / max(goal.target, 1)
        case "steps":
            let today = context.all(HealthDay.self).first { Calendar.current.isDateInToday($0.date) }
            return (today?.steps ?? 0) / max(goal.target, 1)
        default:
            return goal.achieved == nil ? 0 : 1
        }
    }

    static func evaluate(context: ModelContext) {
        for goal in context.all(Goal.self) where goal.achieved == nil && goal.kind != "custom" {
            if progress(goal, context: context) >= 1 {
                goal.achieved = .now
                Reminders.celebrate(goal.title)
            }
        }
        try? context.save()
    }
}

struct GoalRow: View {
    @Environment(\.modelContext) private var context
    let goal: Goal

    var body: some View {
        let value = goal.achieved != nil ? 1 : min(max(GoalEngine.progress(goal, context: context), 0), 1)
        VStack(alignment: .leading, spacing: 6) {
            AdaptiveStack(alignment: .leading, spacing: 8) {
                IconTile(
                    systemImage: goal.achieved == nil ? "target" : "rosette",
                    color: goal.achieved == nil ? CardPalette.mint.tileColor : CardPalette.solar.tileColor,
                    size: 28
                )
                Text(goal.title).font(.rowTitle).foregroundStyle(Color.ink)
                Spacer(minLength: 4)
                StatusPill(
                    text: goal.achieved == nil ? "\(Int((value * 100).rounded()))%" : "Done",
                    symbol: goal.achieved == nil ? "chart.line.uptrend.xyaxis" : "checkmark.circle.fill",
                    color: goal.achieved == nil ? CardPalette.mint.accent : .success
                )
            }
            ProgressView(value: value)
                .tint(goal.achieved == nil ? CardPalette.mint.tileColor : Color.success)
                .animation(.smooth(duration: 0.35), value: value)
        }
        .accessibilityElement(children: .combine)
    }
}

struct GoalsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var profiles: [Profile]
    @Query(sort: \Goal.created) private var goals: [Goal]
    @Query private var workouts: [Workout]
    @State private var kind = "frequency"
    @State private var target = ""
    @State private var title = ""
    @State private var exercise = "Bench Press (Barbell)"
    @State private var celebration = 0

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }

    private var badges: [(title: String, symbol: String, palette: CardPalette, unlocked: Bool)] {
        let count = workouts.count
        let streak = Analytics.streak(workouts.map(\.date))
        return [
            ("First workout", "figure.run", .mint, count >= 1),
            ("10 workouts", "flame.fill", .sunset, count >= 10),
            ("50 workouts", "trophy.fill", .solar, count >= 50),
            ("3-day streak", "bolt.fill", .ocean, streak >= 3),
            ("7-day streak", "star.fill", .lavender, streak >= 7),
            ("Goal reached", "rosette", .berry, goals.contains { $0.achieved != nil })
        ]
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading("Milestones", symbol: "target", color: CardPalette.mint.tileColor)
                    if goals.isEmpty {
                        Text("Create a target below to track progress and unlock badges.")
                            .font(.cardDetail)
                            .foregroundStyle(Color.inkSecondary)
                    } else {
                        ForEach(goals) { goal in
                            HStack(spacing: 8) {
                                GoalRow(goal: goal)
                                if goal.kind == "custom" && goal.achieved == nil {
                                    Button("Done") {
                                        goal.achieved = .now
                                        try? context.save()
                                        Reminders.celebrate(goal.title)
                                        celebration += 1
                                    }
                                    .buttonStyle(.glassProminent)
                                    .tint(.success)
                                }
                                Button(role: .destructive) {
                                    context.delete(goal)
                                    try? context.save()
                                } label: {
                                    Image(systemName: "trash").frame(width: 44, height: 44).contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(Color.critical)
                                .accessibilityLabel("Delete goal")
                            }
                            if goal.id != goals.last?.id { Divider() }
                        }
                    }
                }
                .colorfulCard(.mint)

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading("Add a Goal", symbol: "plus.circle.fill", color: CardPalette.indigo.tileColor)
                    Picker("Type", selection: $kind) {
                        Text("Workouts per week").tag("frequency")
                        Text("Target weight").tag("weight")
                        Text("Lift a weight").tag("strength")
                        Text("Daily steps").tag("steps")
                        Text("Custom milestone").tag("custom")
                    }
                    .pickerStyle(.menu)
                    if kind == "custom" {
                        TextField("Milestone title", text: $title)
                            .padding(12)
                            .fieldBackground()
                    }
                    if kind == "strength" {
                        Picker("Exercise", selection: $exercise) {
                            ForEach(Catalog.exercises) { Text($0.name).tag($0.name) }
                        }
                        .pickerStyle(.menu)
                    }
                    if kind != "custom" {
                        NumberRow(title: "Target", text: $target, unit: kind == "weight" || kind == "strength" ? units.weight : "")
                            .padding(12)
                            .fieldBackground()
                    }
                    Button("Add Goal", systemImage: "plus", action: add)
                        .buttonStyle(.glassProminent)
                        .tint(CardPalette.indigo.tileColor)
                        .disabled(kind == "custom" ? title.isEmpty : (target.number ?? 0) <= 0)
                }
                .colorfulCard(.indigo)

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading("Badges", symbol: "medal.fill", color: CardPalette.solar.tileColor)
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                        spacing: 12
                    ) {
                        ForEach(badges, id: \.title) { badge in
                            VStack(spacing: 8) {
                                IconTile(
                                    systemImage: badge.unlocked ? badge.symbol : "lock.fill",
                                    color: badge.unlocked ? badge.palette.tileColor : .inkSecondary,
                                    size: 44,
                                    symbolScale: 0.5
                                )
                                Text(badge.title)
                                    .font(.cardTitle)
                                    .foregroundStyle(Color.ink)
                                    .multilineTextAlignment(.center)
                                StatusPill(
                                    text: badge.unlocked ? "Unlocked" : "Locked",
                                    symbol: badge.unlocked ? "checkmark.circle.fill" : "lock",
                                    color: badge.unlocked ? badge.palette.accent : .inkSecondary
                                )
                            }
                            .frame(maxWidth: .infinity)
                            .colorfulCard(badge.unlocked ? badge.palette : .neutral, cornerRadius: 20, padding: 14)
                            .opacity(badge.unlocked ? 1 : 0.72)
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .navigationTitle("Goals")
        .overlay(CelebrationBurst(trigger: celebration))
        .sensoryFeedback(.success, trigger: celebration)
        .onAppear { GoalEngine.evaluate(context: context) }
    }

    private func add() {
        let raw = target.number ?? 0
        let value = kind == "weight" || kind == "strength" ? units.kg(raw) : raw
        let shown: String = switch kind {
        case "weight": "Reach \(raw.clean) \(units.weight)"
        case "strength": "\(exercise) \(raw.clean) \(units.weight)"
        case "frequency": "\(raw.clean) workouts a week"
        case "steps": "\(raw.clean) steps a day"
        default: title
        }
        context.insert(Goal(title: shown, kind: kind, target: value, exercise: exercise))
        if kind == "weight" { profiles.first?.goalWeightKg = value }
        try? context.save()
        target = ""; title = ""
    }
}

struct HistoryScreen: View {
    @Query private var weights: [WeightEntry]
    @Query private var workouts: [Workout]
    @Query private var food: [FoodEntry]
    @Query private var measurements: [MeasurementEntry]
    @Query private var goals: [Goal]
    @Query private var profiles: [Profile]
    @State private var search = ""

    private struct Event: Identifiable {
        let id: UUID
        let date: Date
        let text: String
        let symbol: String
        let color: Color
    }

    private var events: [Event] {
        let units = Units(metric: profiles.first?.metric ?? true)
        var list: [Event] = weights.map {
            Event(id: $0.id, date: $0.date, text: "Weight \(units.weightText($0.kg)) \($0.note)", symbol: "scalemass.fill", color: CardPalette.indigo.tileColor)
        }
        list += workouts.map {
            Event(id: $0.id, date: $0.date, text: "\($0.name): \($0.exercises.map(\.name).joined(separator: ", ")) \($0.notes)", symbol: "dumbbell.fill", color: CardPalette.sunset.tileColor)
        }
        list += food.map {
            Event(id: $0.id, date: $0.date, text: "\($0.meal): \($0.name), \($0.kcal.clean) kcal", symbol: "fork.knife", color: CardPalette.coral.tileColor)
        }
        list += measurements.map {
            Event(id: $0.id, date: $0.date, text: "\($0.type) \(units.show($0.value, type: $0.type).clean) \(units.unit(for: $0.type))", symbol: "ruler.fill", color: CardPalette.berry.tileColor)
        }
        list += goals.compactMap { goal in
            goal.achieved.map { Event(id: goal.id, date: $0, text: "Achieved: \(goal.title)", symbol: "rosette", color: CardPalette.solar.tileColor) }
        }
        return list.filter { search.isEmpty || $0.text.localizedStandardContains(search) }.sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            if events.isEmpty {
                ContentUnavailableView("No Matching Events", systemImage: "clock.arrow.circlepath", description: Text("Log workouts, weight, or meals to build your timeline."))
            } else {
                ForEach(events) { event in
                    HStack(spacing: 12) {
                        IconTile(systemImage: event.symbol, color: event.color, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.text).font(.rowTitle).foregroundStyle(Color.ink)
                            Text(event.date, format: .dateTime.month(.abbreviated).day().year().hour().minute())
                                .font(.note)
                                .foregroundStyle(Color.inkSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .searchable(text: $search, prompt: "Search timeline")
        .navigationTitle("Timeline")
    }
}
