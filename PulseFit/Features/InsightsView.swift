import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
    private var component: Calendar.Component { period == "Week" ? .weekOfYear : period == "Month" ? .month : .year }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    Picker("Range", selection: $range) {
                        ForEach(ChartRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .sensoryFeedback(.selection, trigger: range)

                    AISummaryCard()
                        .staggeredAppear(index: 0)

                    summaryCard
                        .staggeredAppear(index: 1)

                    weightChart
                        .staggeredAppear(index: 2)

                    measurementChart
                        .staggeredAppear(index: 3)

                    trainingCharts
                        .staggeredAppear(index: 4)

                    strengthChart
                        .staggeredAppear(index: 5)

                    muscleChart
                        .staggeredAppear(index: 6)

                    healthChart("Steps", symbol: "figure.walk", palette: .mint) { $0.steps }
                    healthChart("Active Energy (kcal)", symbol: "flame.fill", palette: .sunset) { $0.activeKcal }
                    healthChart("Sleep (hours)", symbol: "bed.double.fill", palette: .lavender) { $0.sleepHours }
                    healthChart("Resting Heart Rate (bpm)", symbol: "heart.fill", palette: .health) { $0.restingHR }

                    recordsCard
                    goalListCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen()
            .navigationTitle("Insights")
        }
    }

    private func block<Content: View>(_ title: String, symbol: String, palette: CardPalette, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AdaptiveStack(alignment: .leading, spacing: 10) {
                if !dynamicTypeSize.isAccessibilitySize {
                    IconTile(systemImage: symbol, color: palette.tileColor, size: 30)
                }
                Text(title)
                    .font(.sectionTitle)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .colorfulCard(palette)
    }

    private var summaryCard: some View {
        let calendar = Calendar.current
        let now = calendar.dateInterval(of: component, for: .now)
        let before = calendar.date(byAdding: component, value: -1, to: .now).flatMap { calendar.dateInterval(of: component, for: $0) }
        return block("Period Comparison", symbol: "chart.bar.doc.horizontal.fill", palette: .indigo) {
            Picker("Period", selection: $period) {
                ForEach(["Week", "Month", "Year"], id: \.self) { Text($0) }
            }
            .pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: period)

            compareRow("Workouts", now, before) { Double($0.count) }
            Divider()
            compareRow("Minutes", now, before) { $0.reduce(0) { $0 + $1.minutes } }
            Divider()
            compareRow("Volume (\(units.weight))", now, before) { units.show(kg: $0.reduce(0) { $0 + Analytics.volume($1.exercises) }) }

            Text("This \(period.lowercased()) so far, against the full previous \(period.lowercased()).")
                .font(.note)
                .foregroundStyle(Color.inkSecondary)
        }
    }

    private func compareRow(_ title: String, _ now: DateInterval?, _ before: DateInterval?, value: ([Workout]) -> Double) -> some View {
        let current = value(workouts.filter { now?.contains($0.date) ?? false })
        let previous = value(workouts.filter { before?.contains($0.date) ?? false })
        let diff = current - previous
        return AdaptiveStack(alignment: .leading, spacing: 8) {
            Text(title).font(.rowTitle).foregroundStyle(Color.ink)
            Spacer(minLength: 4)
            Text(current.clean)
                .font(.statNumber)
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText())
            StatusPill(
                text: "prev \(previous.clean)",
                symbol: diff > 0 ? "arrow.up.right" : diff < 0 ? "arrow.down.right" : "equal",
                color: diff >= 0 ? CardPalette.indigo.accent : .warning
            )
        }
    }

    private var weightChart: some View {
        let points = Analytics.dailyAverages(weights.filter { $0.date >= range.start }.map { Point(date: $0.date, value: units.show(kg: $0.kg)) })
        return block("Weight Trend", symbol: "scalemass.fill", palette: .ocean) {
            TrendChart(
                points: points,
                average: Analytics.movingAverage(points),
                goal: units.show(kg: profiles.first?.goalWeightKg ?? 0),
                color: CardPalette.ocean.tileColor
            )
        }
    }

    private var measurementChart: some View {
        let types = Array(Set(measurements.map(\.type) + [measurement])).sorted()
        let points = measurements.filter { $0.type == measurement && $0.date >= range.start }
            .map { Point(date: $0.date, value: units.show($0.value, type: measurement)) }
        return block("Measurements", symbol: "ruler.fill", palette: .berry) {
            Picker("Measurement", selection: $measurement) {
                ForEach(types, id: \.self) { Text($0) }
            }
            .pickerStyle(.menu)
            TrendChart(points: points, color: CardPalette.berry.tileColor)
        }
    }

    private var trainingCharts: some View {
        VStack(spacing: 16) {
            block("Workouts per Week", symbol: "figure.run", palette: .mint) {
                TrendChart(
                    points: Analytics.bucket(inRange.map { Point(date: $0.date, value: 1) }, by: .weekOfYear, sum: true),
                    bars: true,
                    color: CardPalette.mint.tileColor
                )
            }
            block("Weekly Volume (\(units.weight))", symbol: "dumbbell.fill", palette: .coral) {
                TrendChart(
                    points: Analytics.bucket(inRange.map { Point(date: $0.date, value: units.show(kg: Analytics.volume($0.exercises))) }, by: .weekOfYear, sum: true),
                    bars: true,
                    color: CardPalette.coral.tileColor
                )
            }
        }
    }

    private func best(_ workout: Workout, _ name: String) -> Double {
        workout.exercises.filter { $0.name == name }.flatMap(\.sets).filter(\.done)
            .map { Analytics.oneRepMax(kg: $0.kg, reps: $0.reps) }.max() ?? 0
    }

    private var strengthChart: some View {
        block("Strength (Est. 1RM)", symbol: "bolt.fill", palette: .sunset) {
            if exerciseNames.isEmpty {
                ContentUnavailableView("No Sets Yet", systemImage: "dumbbell", description: Text("Log sets in Workouts to track estimated 1-rep max progress."))
            } else {
                Picker("Exercise", selection: Binding(get: { chosen }, set: { exercise = $0 })) {
                    ForEach(exerciseNames, id: \.self) { Text($0) }
                }
                .pickerStyle(.menu)
                TrendChart(
                    points: inRange.compactMap { workout in
                        let value = best(workout, chosen)
                        return value > 0 ? Point(date: workout.date, value: units.show(kg: value)) : nil
                    },
                    color: CardPalette.sunset.tileColor
                )
            }
        }
    }

    private var muscleChart: some View {
        var counts: [String: Int] = [:]
        for item in inRange.flatMap(\.exercises) {
            counts[item.muscle, default: 0] += item.sets.filter(\.done).count
        }
        let rows = counts.sorted { $0.value > $1.value }
        return block("Sets by Muscle Group", symbol: "figure.strengthtraining.traditional", palette: .solar) {
            if rows.isEmpty {
                Text("Complete sets in this range to see your muscle balance.")
                    .font(.cardDetail)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                Chart(rows, id: \.key) { row in
                    BarMark(x: .value("Sets", row.value), y: .value("Muscle", row.key))
                        .foregroundStyle(CardPalette.solar.tileColor.gradient)
                        .cornerRadius(6)
                        .annotation(position: .trailing) {
                            Text(row.value, format: .number)
                                .font(.metricCaption)
                                .foregroundStyle(Color.ink)
                        }
                }
                .frame(height: CGFloat(rows.count * 38 + 20))
                .animation(.smooth(duration: 0.35), value: rows.map(\.value))
            }
        }
    }

    private func healthChart(_ title: String, symbol: String, palette: CardPalette, value: (HealthDay) -> Double) -> some View {
        let points = health.filter { $0.date >= range.start && value($0) > 0 }.map { Point(date: $0.date, value: value($0)) }
        return block(title, symbol: symbol, palette: palette) {
            TrendChart(points: points, bars: title != "Resting Heart Rate (bpm)", color: palette.tileColor)
        }
    }

    private var recordsCard: some View {
        block("Personal Records", symbol: "trophy.fill", palette: .solar) {
            if exerciseNames.isEmpty {
                Text("Records appear automatically after your first completed set.")
                    .font(.cardDetail)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                ForEach(exerciseNames, id: \.self) { name in
                    let value = workouts.map { best($0, name) }.max() ?? 0
                    if value > 0 {
                        AdaptiveStack(alignment: .leading, spacing: 8) {
                            Text(name).font(.rowTitle).foregroundStyle(Color.ink)
                            Spacer(minLength: 4)
                            StatusPill(text: "\(units.weightText(value)) est.", symbol: "medal.fill", color: CardPalette.solar.accent)
                        }
                    }
                }
            }
        }
    }

    private var goalListCard: some View {
        block("Active Goals", symbol: "target", palette: .mint) {
            if goals.isEmpty {
                Text("Add personal goals from Home > Goals & Badges.")
                    .font(.cardDetail)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                ForEach(goals) { goal in GoalRow(goal: goal) }
            }
        }
    }
}

/// Short written review from the coach (on-device unless the user chose a remote API).
struct AISummaryCard: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("aiSummary") private var text = ""
    @State private var busy = false
    @State private var problem = ""

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            AdaptiveStack(alignment: .leading, spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.symbolLarge)
                    .foregroundStyle(.white)
                    .symbolEffect(.variableColor.iterative, isActive: busy && !reduceMotion)
                    .accessibilityHidden(true)
                Text("Weekly AI Summary")
                    .font(.sectionTitle)
                    .foregroundStyle(.white)
            }

            if !text.isEmpty {
                Text(text)
                    .font(.cardDetail)
                    .foregroundStyle(Color.white.opacity(0.95))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                Text("Get a concise summary of your last 7 days using only your recorded on-device data.")
                    .font(.cardDetail)
                    .foregroundStyle(Color.white.opacity(0.90))
            }

            if !problem.isEmpty {
                Text(problem)
                    .font(.note)
                    .foregroundStyle(Color.white.opacity(0.95))
                    .padding(10)
                    .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Button {
                busy = true
                problem = ""
                Task {
                    do {
                        let reply = try await CoachService.reply(
                            to: "Review my last 7 days of weight, workouts, activity and sleep in under 100 words. Use only recorded data.",
                            history: [],
                            context: context
                        )
                        withAnimation(.smooth(duration: 0.3)) { text = reply.text }
                    } catch {
                        problem = error.localizedDescription
                    }
                    busy = false
                }
            } label: {
                Label(busy ? "Writing Summary…" : text.isEmpty ? "Summarize My Week" : "Refresh Summary", systemImage: "wand.and.stars")
                    .font(.buttonLabel)
                    .frame(minHeight: 40)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(Color(hex: 0x4C1D95))
            .disabled(busy)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x4F46E5), Color(hex: 0x7C3AED), Color(hex: 0xC026D3)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
        .shadow(color: Color(hex: 0x6D28D9).opacity(0.26), radius: 14, x: 0, y: 7)
    }
}
