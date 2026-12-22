import SwiftUI
import SwiftData

struct NutritionView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \FoodEntry.date, order: .reverse) private var food: [FoodEntry]
    @Query(sort: \WaterEntry.date, order: .reverse) private var water: [WaterEntry]
    @State private var day = Date.now
    @State private var adding = false
    @State private var custom = ""

    private var today: [FoodEntry] { food.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } }
    private var drinks: [WaterEntry] { water.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } }
    private var waterTotal: Double { drinks.reduce(0) { $0 + $1.ml } }

    var body: some View {
        List {
            Section {
                DatePicker("Day", selection: $day, in: ...Date.now, displayedComponents: .date)
                total("Calories", today.reduce(0) { $0 + $1.kcal }, profiles.first?.calorieGoal ?? 0, "kcal")
                total("Protein", today.reduce(0) { $0 + $1.protein }, profiles.first?.proteinGoal ?? 0, "g")
                total("Carbs", today.reduce(0) { $0 + $1.carbs }, profiles.first?.carbGoal ?? 0, "g")
                total("Fat", today.reduce(0) { $0 + $1.fat }, profiles.first?.fatGoal ?? 0, "g")
            }
            Section("Water") {
                total("Water", waterTotal, profiles.first?.waterGoalMl ?? 0, "ml")
                HStack {
                    ForEach([250.0, 500.0], id: \.self) { ml in
                        Button("+\(ml.clean) ml") { add(ml) }.buttonStyle(.bordered)
                    }
                }
                NumberRow(title: "Other amount", text: $custom, unit: "ml")
                Button("Add amount") { add(custom.number ?? 0); custom = "" }.disabled((custom.number ?? 0) <= 0 || (custom.number ?? 0) > 3000)
                ForEach(drinks) { entry in
                    LabeledContent(entry.date.formatted(date: .omitted, time: .shortened), value: "\(entry.ml.clean) ml")
                        .swipeActions { Button("Delete", role: .destructive) { context.delete(entry) } }
                }
            }
            Section("Meals") {
                if today.isEmpty { Text("Nothing logged for this day.") }
                ForEach(today) { entry in
                    VStack(alignment: .leading) {
                        Text(entry.name)
                        Text("\(entry.meal) · \(entry.kcal.clean) kcal · P \(entry.protein.clean) C \(entry.carbs.clean) F \(entry.fat.clean)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { context.delete(entry) } }
                }
            }
        }
        .screenStyle()
        .navigationTitle("Nutrition")
        .toolbar { Button("Add meal", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { FoodSheet() }
    }

    private func total(_ title: String, _ value: Double, _ goal: Double, _ unit: String) -> some View {
        VStack(alignment: .leading) {
            LabeledContent(title, value: "\(value.clean) / \(goal.clean) \(unit)")
            ProgressView(value: min(value, max(goal, 1)), total: max(goal, 1))
        }
    }

    private func add(_ ml: Double) {
        context.insert(WaterEntry(date: Calendar.current.isDateInToday(day) ? .now : day, ml: ml))
        try? context.save()
    }
}

struct FoodSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \FoodEntry.date, order: .reverse) private var history: [FoodEntry]
    @State private var meal = "Breakfast"
    @State private var name = ""
    @State private var kcal = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var date = Date.now

    /// The person's own past foods first, so custom foods are reusable.
    private var recent: [FoodEntry] {
        var seen = Set<String>()
        return history.filter { seen.insert($0.name).inserted }.prefix(8).map { $0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Meal", selection: $meal) { ForEach(["Breakfast", "Lunch", "Dinner", "Snack"], id: \.self) { Text($0) } }
                DatePicker("When", selection: $date, in: ...Date.now)
                Menu("Fill from a recent or common food") {
                    ForEach(recent) { item in Button(item.name) { fill(item.name, item.kcal, item.protein, item.carbs, item.fat) } }
                    Divider()
                    ForEach(Catalog.foods, id: \.name) { item in Button(item.name) { fill(item.name, item.kcal, item.p, item.c, item.f) } }
                }
                TextField("Food name", text: $name)
                NumberRow(title: "Calories", text: $kcal, unit: "kcal")
                NumberRow(title: "Protein", text: $protein, unit: "g")
                NumberRow(title: "Carbs", text: $carbs, unit: "g")
                NumberRow(title: "Fat", text: $fat, unit: "g")
                Text("Built-in values are rough estimates. Edit them to match your portion.").font(.footnote)
            }
            .navigationTitle("Log food")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        context.insert(FoodEntry(date: date, meal: meal, name: name, kcal: kcal.number ?? 0,
                                                 protein: protein.number ?? 0, carbs: carbs.number ?? 0, fat: fat.number ?? 0))
                        try? context.save()
                        dismiss()
                    }
                    .disabled(name.isEmpty || kcal.number == nil)
                }
            }
        }
    }

    private func fill(_ n: String, _ k: Double, _ p: Double, _ c: Double, _ f: Double) {
        name = n; kcal = k.plain; protein = p.plain; carbs = c.plain; fat = f.plain
    }
}

@MainActor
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
        case "water":
            let total = context.all(WaterEntry.self).filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.ml }
            return total / max(goal.target, 1)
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
        VStack(alignment: .leading) {
            Label(goal.title, systemImage: goal.achieved == nil ? "target" : "rosette")
            ProgressView(value: value)
        }
    }
}

struct GoalsView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \Goal.created) private var goals: [Goal]
    @Query private var workouts: [Workout]
    @State private var kind = "frequency"
    @State private var target = ""
    @State private var title = ""
    @State private var exercise = "Bench press"

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }

    private var badges: [(String, Bool)] {
        let count = workouts.count
        let streak = Analytics.streak(workouts.map(\.date))
        return [("First workout", count >= 1), ("10 workouts", count >= 10), ("50 workouts", count >= 50),
                ("3-day streak", streak >= 3), ("7-day streak", streak >= 7), ("Goal reached", goals.contains { $0.achieved != nil })]
    }

    var body: some View {
        List {
            Section("Goals and milestones") {
                ForEach(goals) { goal in
                    GoalRow(goal: goal)
                        .swipeActions {
                            Button("Delete", role: .destructive) { context.delete(goal) }
                            if goal.kind == "custom" { Button("Done") { goal.achieved = .now; Reminders.celebrate(goal.title) } }
                        }
                }
            }
            Section("Add a goal") {
                Picker("Type", selection: $kind) {
                    Text("Workouts per week").tag("frequency"); Text("Target weight").tag("weight")
                    Text("Lift a weight").tag("strength"); Text("Daily steps").tag("steps")
                    Text("Daily water (ml)").tag("water"); Text("Custom milestone").tag("custom")
                }
                if kind == "custom" { TextField("Milestone", text: $title) }
                if kind == "strength" { Picker("Exercise", selection: $exercise) { ForEach(Catalog.exercises) { Text($0.name).tag($0.name) } } }
                if kind != "custom" { NumberRow(title: "Target", text: $target, unit: kind == "weight" || kind == "strength" ? units.weight : "") }
                Button("Add goal", action: add).disabled(kind == "custom" ? title.isEmpty : (target.number ?? 0) <= 0)
            }
            Section("Badges") {
                ForEach(badges, id: \.0) { badge in
                    Label(badge.0 + (badge.1 ? "" : " (locked)"), systemImage: badge.1 ? "medal.fill" : "lock")
                }
            }
        }
        .screenStyle()
        .navigationTitle("Goals")
        .onAppear { GoalEngine.evaluate(context: context) }
    }

    private func add() {
        let raw = target.number ?? 0
        let value = kind == "weight" || kind == "strength" ? units.kg(raw) : raw
        let shown: String = kind == "weight" ? "Reach \(raw.clean) \(units.weight)"
            : kind == "strength" ? "\(exercise) \(raw.clean) \(units.weight)"
            : kind == "frequency" ? "\(raw.clean) workouts a week"
            : kind == "steps" ? "\(raw.clean) steps a day"
            : kind == "water" ? "\(raw.clean) ml water a day" : title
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
    }

    private var events: [Event] {
        let units = Units(metric: profiles.first?.metric ?? true)
        var list: [Event] = weights.map { Event(id: $0.id, date: $0.date, text: "Weight \(units.weightText($0.kg)) \($0.note)", symbol: "scalemass") }
        list += workouts.map { Event(id: $0.id, date: $0.date, text: "\($0.name): \($0.exercises.map(\.name).joined(separator: ", ")) \($0.notes)", symbol: "dumbbell") }
        list += food.map { Event(id: $0.id, date: $0.date, text: "\($0.meal): \($0.name), \($0.kcal.clean) kcal", symbol: "fork.knife") }
        list += measurements.map { Event(id: $0.id, date: $0.date, text: "\($0.type) \(units.show($0.value, type: $0.type).clean) \(units.unit(for: $0.type))", symbol: "ruler") }
        list += goals.compactMap { goal in goal.achieved.map { Event(id: goal.id, date: $0, text: "Achieved: \(goal.title)", symbol: "rosette") } }
        return list.filter { search.isEmpty || $0.text.localizedStandardContains(search) }.sorted { $0.date > $1.date }
    }

    var body: some View {
        List(events) { event in
            Label {
                VStack(alignment: .leading) {
                    Text(event.text)
                    Text(event.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                }
            } icon: { Image(systemName: event.symbol) }
        }
        .searchable(text: $search)
        .screenStyle()
        .navigationTitle("Timeline")
    }
}
