import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query(sort: \MeasurementEntry.date) private var measurements: [MeasurementEntry]
    @Query(sort: \Workout.date) private var workouts: [Workout]
    @Query(sort: \HealthDay.date) private var health: [HealthDay]
    @Query private var goals: [Goal]
    @State private var range = ChartRange.quarter
    @State private var period = "Week"
    @State private var measurement = "Waist"
    @State private var exercise = ""

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var inRange: [Workout] { workouts.filter { $0.date >= range.start } }
    private var exerciseNames: [String] { Array(Set(workouts.flatMap { $0.exercises.map(\.name) })).sorted() }
    private var chosen: String { exercise.isEmpty ? (exerciseNames.first ?? "") : exercise }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    Picker("Range", selection: $range) { ForEach(ChartRange.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    AISummaryCard()
                    summary
                    weightChart
                    measurementChart
                    trainingCharts
                    strengthChart
                    muscleChart
                    healthChart("Steps", color: Theme.green) { $0.steps }
                    healthChart("Active energy (kcal)", color: Theme.warm) { $0.activeKcal }
                    healthChart("Sleep (hours)", color: Theme.violet) { $0.sleepHours }
                    records
                    goalList
                }
                .padding(20)
            }
            .screenStyle()
            .navigationTitle("Insights")
        }
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.title)
            content()
        }
        .card(Theme.paper(title))
    }

    private var component: Calendar.Component { period == "Week" ? .weekOfYear : period == "Month" ? .month : .year }

    private var summary: some View {
        block("Summary") {
            Picker("Period", selection: $period) { ForEach(["Week", "Month", "Year"], id: \.self) { Text($0) } }.pickerStyle(.segmented)
            let calendar = Calendar.current
            let now = calendar.dateInterval(of: component, for: .now)
            let before = calendar.date(byAdding: component, value: -1, to: .now).flatMap { calendar.dateInterval(of: component, for: $0) }
            compare("Workouts", now, before) { Double($0.count) }
            compare("Minutes", now, before) { $0.reduce(0) { $0 + $1.minutes } }
            compare("Volume (\(units.weight))", now, before) { units.show(kg: $0.reduce(0) { $0 + Analytics.volume($1.exercises) }) }
            Text("This \(period.lowercased()) so far, against the whole previous one.").font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private func compare(_ title: String, _ now: DateInterval?, _ before: DateInterval?, value: ([Workout]) -> Double) -> some View {
        let current = value(workouts.filter { now?.contains($0.date) ?? false })
        let previous = value(workouts.filter { before?.contains($0.date) ?? false })
        return LabeledContent(title, value: "\(current.clean)  (previous \(previous.clean))")
    }

    private var weightChart: some View {
        let points = Analytics.dailyAverages(weights.filter { $0.date >= range.start }.map { Point(date: $0.date, value: units.show(kg: $0.kg)) })
        return block("Weight") {
            TrendChart(points: points, average: Analytics.movingAverage(points), goal: units.show(kg: profiles.first?.goalWeightKg ?? 0))
        }
    }

    private var measurementChart: some View {
        let types = Array(Set(measurements.map(\.type) + [measurement])).sorted()
        let points = measurements.filter { $0.type == measurement && $0.date >= range.start }
            .map { Point(date: $0.date, value: units.show($0.value, type: measurement)) }
        return block("Measurements") {
            Picker("Measurement", selection: $measurement) { ForEach(types, id: \.self) { Text($0) } }
            TrendChart(points: points, color: Theme.violet)
        }
    }

    private var trainingCharts: some View {
        VStack(spacing: 16) {
            block("Workouts per week") {
                TrendChart(points: Analytics.bucket(inRange.map { Point(date: $0.date, value: 1) }, by: .weekOfYear, sum: true), bars: true)
            }
            block("Weekly volume (\(units.weight))") {
                TrendChart(points: Analytics.bucket(inRange.map { Point(date: $0.date, value: units.show(kg: Analytics.volume($0.exercises))) }, by: .weekOfYear, sum: true), bars: true, color: Theme.blue)
            }
        }
    }

    private func best(_ workout: Workout, _ name: String) -> Double {
        workout.exercises.filter { $0.name == name }.flatMap(\.sets).filter(\.done)
            .map { Analytics.oneRepMax(kg: $0.kg, reps: $0.reps) }.max() ?? 0
    }

    private var strengthChart: some View {
        block("Strength (estimated 1-rep max)") {
            if exerciseNames.isEmpty {
                Text("Log sets to see strength progress.")
            } else {
                Picker("Exercise", selection: Binding(get: { chosen }, set: { exercise = $0 })) { ForEach(exerciseNames, id: \.self) { Text($0) } }
                TrendChart(points: inRange.compactMap { workout in
                    let value = best(workout, chosen)
                    return value > 0 ? Point(date: workout.date, value: units.show(kg: value)) : nil
                }, color: Theme.warm)
            }
        }
    }

    private var muscleChart: some View {
        var counts: [String: Int] = [:]
        for item in inRange.flatMap(\.exercises) { counts[item.muscle, default: 0] += item.sets.filter(\.done).count }
        let rows = counts.sorted { $0.value > $1.value }
        return block("Sets by muscle group") {
            if rows.isEmpty {
                Text("No completed sets in this range.")
            } else {
                Chart(rows, id: \.key) { row in
                    BarMark(x: .value("Sets", row.value), y: .value("Muscle", row.key))
                        .annotation(position: .trailing) { Text("\(row.value)").font(.caption) }
                }
                .frame(height: CGFloat(rows.count * 36 + 20))
            }
        }
    }

    private func healthChart(_ title: String, color: Color, value: (HealthDay) -> Double) -> some View {
        let points = health.filter { $0.date >= range.start && value($0) > 0 }.map { Point(date: $0.date, value: value($0)) }
        return block(title) { TrendChart(points: points, bars: true, color: color) }
    }

    private var records: some View {
        block("Personal records") {
            if exerciseNames.isEmpty { Text("Records appear after your first completed set.") }
            ForEach(exerciseNames, id: \.self) { name in
                let value = workouts.map { best($0, name) }.max() ?? 0
                if value > 0 { LabeledContent(name, value: "\(units.weightText(value)) est.") }
            }
        }
    }

    private var goalList: some View {
        block("Goals") {
            if goals.isEmpty { Text("Add goals from Home.") }
            ForEach(goals) { goal in GoalRow(goal: goal) }
        }
    }
}

/// A short written review from the coach (on-device unless you chose an API).
struct AISummaryCard: View {
    @Environment(\.modelContext) private var context
    @AppStorage("aiSummary") private var text = ""
    @State private var busy = false
    @State private var problem = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI summary", systemImage: "sparkles").font(Theme.title)
                .symbolEffect(.pulse, isActive: busy)
            if !text.isEmpty { Text(text).transition(.opacity) }
            if !problem.isEmpty { Text(problem).font(.footnote).foregroundStyle(Theme.warm) }
            Button(busy ? "Writing…" : text.isEmpty ? "Summarise my week" : "Refresh") {
                busy = true; problem = ""
                Task {
                    do {
                        let reply = try await CoachService.reply(to: "Review my last 7 days of weight, workouts, activity and sleep in under 100 words. Use only recorded data.", history: [], context: context)
                        withAnimation { text = reply.text }
                    } catch { problem = error.localizedDescription }
                    busy = false
                }
            }
            .buttonStyle(.glassProminent).disabled(busy)
        }
        .card(Theme.lilac)
    }
}
