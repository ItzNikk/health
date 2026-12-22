import SwiftUI
import SwiftData

struct NutritionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var profiles: [Profile]
    @Query(sort: \FoodEntry.date, order: .reverse) private var food: [FoodEntry]
    @Query(sort: \WaterEntry.date, order: .reverse) private var water: [WaterEntry]

    @State private var day = Date.now
    @State private var adding = false
    @State private var custom = ""
    @State private var waterTaps = 0
    @State private var celebration = 0

    private var health: HealthService { .shared }
    private var today: [FoodEntry] { food.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } }
    private var drinks: [WaterEntry] { water.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } }
    private var waterTotal: Double { drinks.reduce(0) { $0 + $1.ml } }
    private var totalKcal: Double { today.reduce(0) { $0 + $1.kcal } }
    private var totalProtein: Double { today.reduce(0) { $0 + $1.protein } }
    private var totalCarbs: Double { today.reduce(0) { $0 + $1.carbs } }
    private var totalFat: Double { today.reduce(0) { $0 + $1.fat } }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    DatePicker("Day", selection: $day, in: ...Date.now, displayedComponents: .date)
                        .font(.rowTitle)
                    macroBar("Calories", totalKcal, profiles.first?.calorieGoal ?? 0, "kcal", CardPalette.coral.tileColor)
                    macroBar("Protein", totalProtein, profiles.first?.proteinGoal ?? 0, "g", CardPalette.indigo.tileColor)
                    macroBar("Carbs", totalCarbs, profiles.first?.carbGoal ?? 0, "g", CardPalette.solar.tileColor)
                    macroBar("Fat", totalFat, profiles.first?.fatGoal ?? 0, "g", CardPalette.berry.tileColor)
                }
                .colorfulCard(.coral)

                hydrationCard
                mealsCard
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .navigationTitle("Nutrition")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Meal", systemImage: "plus") { adding = true }
            }
        }
        .overlay(CelebrationBurst(trigger: celebration))
        .sensoryFeedback(.success, trigger: waterTaps)
        .sensoryFeedback(.success, trigger: celebration)
        .sheet(isPresented: $adding) { FoodSheet() }
    }

    private var hydrationCard: some View {
        let goal = profiles.first?.waterGoalMl ?? 2500
        return VStack(alignment: .leading, spacing: 12) {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                AnimatedRing(progress: goal > 0 ? waterTotal / goal : 0, color: CardPalette.ocean.tileColor, secondaryColor: Color(hex: 0x38BDF8), symbol: "drop.fill")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Hydration").font(.sectionTitle).foregroundStyle(Color.ink)
                    Text("\(waterTotal.clean) / \(goal.clean) ml")
                        .font(.statNumber)
                        .foregroundStyle(Color.ink)
                        .contentTransition(.numericText())
                    Text(health.writes && health.autoWriteWater ? "Saves automatically to Apple Health" : "Stored on this iPhone")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }

            GlassEffectContainer(spacing: 10) {
                AdaptiveStack(alignment: .leading, spacing: 10) {
                    ForEach([250.0, 500.0], id: \.self) { ml in
                        Button {
                            addWater(ml)
                        } label: {
                            Label("+\(ml.clean) ml", systemImage: "drop.fill")
                                .font(.buttonLabel)
                                .frame(maxWidth: .infinity, minHeight: 42)
                        }
                        .buttonStyle(.glass)
                    }
                }
            }

            HStack(spacing: 10) {
                NumberRow(title: "Other amount", text: $custom, unit: "ml")
                    .padding(10)
                    .fieldBackground()
                Button("Add") {
                    addWater(custom.number ?? 0)
                    custom = ""
                }
                .buttonStyle(.glassProminent)
                .tint(CardPalette.ocean.tileColor)
                .disabled((custom.number ?? 0) <= 0 || (custom.number ?? 0) > 3000)
            }

            if !drinks.isEmpty {
                Divider()
                ForEach(drinks) { entry in
                    HStack {
                        Text(entry.date, format: .dateTime.hour().minute())
                            .font(.rowSubtitle)
                            .foregroundStyle(Color.inkSecondary)
                        Spacer()
                        Text("\(entry.ml.clean) ml")
                            .font(.rowTitle)
                            .foregroundStyle(Color.ink)
                        Button(role: .destructive) {
                            context.delete(entry)
                            try? context.save()
                        } label: {
                            Image(systemName: "trash").frame(width: 44, height: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.critical)
                        .accessibilityLabel("Delete water entry")
                    }
                }
            }
        }
        .colorfulCard(.ocean)
    }

    private var mealsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Meals", symbol: "fork.knife", color: CardPalette.coral.tileColor)
            if today.isEmpty {
                ContentUnavailableView("No Meals Logged", systemImage: "fork.knife", description: Text("Tap Add Meal to log breakfast, lunch, dinner, or a snack."))
            } else {
                ForEach(today) { entry in
                    AdaptiveStack(alignment: .leading, spacing: 10) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            IconTile(systemImage: mealSymbol(entry.meal), color: CardPalette.forKey(entry.meal).tileColor, size: 30)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).font(.rowTitle).foregroundStyle(Color.ink)
                            Text("\(entry.meal) · \(entry.kcal.clean) kcal · P \(entry.protein.clean) C \(entry.carbs.clean) F \(entry.fat.clean)")
                                .font(.note)
                                .foregroundStyle(Color.inkSecondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            context.delete(entry)
                            try? context.save()
                        } label: {
                            Image(systemName: "trash").frame(width: 44, height: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.critical)
                        .accessibilityLabel("Delete meal")
                    }
                    if entry.id != today.last?.id { Divider() }
                }
            }
        }
        .colorfulCard(.neutral)
    }

    private func macroBar(_ title: String, _ value: Double, _ goal: Double, _ unit: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.metricCaption).foregroundStyle(Color.ink)
                Spacer()
                Text("\(value.clean) / \(goal.clean) \(unit)")
                    .font(.note)
                    .monospacedDigit()
                    .foregroundStyle(Color.inkSecondary)
            }
            ProgressView(value: min(value, max(goal, 1)), total: max(goal, 1))
                .tint(tint)
                .animation(.smooth(duration: 0.35), value: value)
        }
    }

    private func mealSymbol(_ meal: String) -> String {
        switch meal {
        case "Breakfast": "sunrise.fill"
        case "Lunch": "sun.max.fill"
        case "Dinner": "moon.stars.fill"
        default: "carrot.fill"
        }
    }

    private func addWater(_ ml: Double) {
        guard ml > 0 else { return }
        let before = waterTotal
        let goal = profiles.first?.waterGoalMl ?? 2500
        let timestamp = Calendar.current.isDateInToday(day) ? Date.now : day
        context.insert(WaterEntry(date: timestamp, ml: ml))
        try? context.save()
        waterTaps += 1
        if goal > 0 && before < goal && before + ml >= goal {
            celebration += 1
        }
        GoalEngine.evaluate(context: context)
        Task { await health.writeWater(ml: ml, date: timestamp) }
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

    private var health: HealthService { .shared }
    private var recent: [FoodEntry] {
        var seen = Set<String>()
        return history.filter { seen.insert($0.name).inserted }.prefix(8).map { $0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Meal", selection: $meal) {
                        ForEach(["Breakfast", "Lunch", "Dinner", "Snack"], id: \.self) { Text($0) }
                    }
                    DatePicker("When", selection: $date, in: ...Date.now)
                    Menu("Fill from recent or common food") {
                        ForEach(recent) { item in
                            Button(item.name) { fill(item.name, item.kcal, item.protein, item.carbs, item.fat) }
                        }
                        if !recent.isEmpty { Divider() }
                        ForEach(Catalog.foods, id: \.name) { item in
                            Button(item.name) { fill(item.name, item.kcal, item.p, item.c, item.f) }
                        }
                    }
                }
                Section {
                    TextField("Food name", text: $name)
                    NumberRow(title: "Calories", text: $kcal, unit: "kcal")
                    NumberRow(title: "Protein", text: $protein, unit: "g")
                    NumberRow(title: "Carbs", text: $carbs, unit: "g")
                    NumberRow(title: "Fat", text: $fat, unit: "g")
                } footer: {
                    Text(health.writes && health.autoWriteNutrition
                         ? "Built-in values are estimates. Saving also writes calories and macros to Apple Health."
                         : "Built-in values are rough estimates. Edit them to match your portion.")
                }
            }
            .navigationTitle("Log Food")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.isEmpty || kcal.number == nil)
                }
            }
        }
    }

    private func fill(_ n: String, _ k: Double, _ p: Double, _ c: Double, _ f: Double) {
        name = n; kcal = k.plain; protein = p.plain; carbs = c.plain; fat = f.plain
    }

    private func save() {
        let k = kcal.number ?? 0, p = protein.number ?? 0, c = carbs.number ?? 0, f = fat.number ?? 0
        let entry = FoodEntry(date: date, meal: meal, name: name, kcal: k, protein: p, carbs: c, fat: f)
        context.insert(entry)
        try? context.save()
        let n = name, when = date
        Task { await health.writeNutrition(kcal: k, protein: p, carbs: c, fat: f, name: n, date: when) }
        dismiss()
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
    @State private var exercise = "Bench press"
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
                        Text("Daily water (ml)").tag("water")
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
        case "water": "\(raw.clean) ml water a day"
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
