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
    @State private var measurement = "Waist"
    @State private var exercise = ""

    private let rangeOptions: [ChartRange] = [.month, .quarter, .year, .all]

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var inRange: [Workout] { workouts.filter { $0.date >= range.start } }
    private var exerciseNames: [String] { Array(Set(workouts.flatMap { $0.exercises.map(\.name) })).sorted() }
    private var chosen: String { exercise.isEmpty ? (exerciseNames.first ?? "") : exercise }

    private var volumeWeeks: Int {
        switch range {
        case .month: 5
        case .quarter: 12
        case .half: 26
        case .year: 52
        case .all: max(12, min(52, weeksSinceFirstWorkout))
        }
    }

    private var weeksSinceFirstWorkout: Int {
        guard let first = workouts.first?.date else { return 12 }
        return max(Int(Date.now.timeIntervalSince(first) / (7 * Analytics.day)) + 1, 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    Picker("Range", selection: $range) {
                        ForEach(rangeOptions) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .sensoryFeedback(.selection, trigger: range)

                    AISummaryCard()
                        .staggeredAppear(index: 0)

                    weeklyVolumeCard
                        .staggeredAppear(index: 1)

                    consistencyGridCard
                        .staggeredAppear(index: 2)

                    strengthChart
                        .staggeredAppear(index: 3)

                    weeklyMuscleCard
                        .staggeredAppear(index: 4)

                    bodyStatsSection
                        .staggeredAppear(index: 5)

                    recordsCard
                        .staggeredAppear(index: 6)

                    healthChart("Steps", symbol: "figure.walk", palette: .mint) { $0.steps }
                    healthChart("Active Energy (kcal)", symbol: "flame.fill", palette: .sunset) { $0.activeKcal }
                    healthChart("Sleep (hours)", symbol: "bed.double.fill", palette: .lavender) { $0.sleepHours }
                    healthChart("Resting Heart Rate (bpm)", symbol: "heart.fill", palette: .health) { $0.restingHR }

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
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private func block<Content: View>(
        _ title: String,
        subtitle: String? = nil,
        symbol: String,
        palette: CardPalette,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AdaptiveStack(alignment: .leading, spacing: 10) {
                if !dynamicTypeSize.isAccessibilitySize {
                    IconTile(systemImage: symbol, color: palette.tileColor, size: 30)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle)
                            .font(.note)
                            .foregroundStyle(Color.inkSecondary)
                    }
                }
            }
            content()
        }
        .colorfulCard(palette, cornerRadius: 22, padding: 16)
    }

    // MARK: - Weekly Volume (BarMark)

    private var weeklyVolumeCard: some View {
        let series = Analytics.volumeSeries(inRange, weeks: volumeWeeks).map {
            Point(date: $0.date, value: units.show(kg: $0.value))
        }
        let total = series.reduce(0) { $0 + $1.value }
        let hasData = series.contains { $0.value > 0 }

        return block(
            "Weekly Volume",
            subtitle: hasData ? "\(total.clean) \(units.weight) total · working sets" : "Working sets only (warm-ups excluded)",
            symbol: "chart.bar.fill",
            palette: .indigo
        ) {
            if !hasData {
                ContentUnavailableView(
                    "No Volume Yet",
                    systemImage: "dumbbell",
                    description: Text("Log completed working sets to track weekly volume.")
                )
                .frame(minHeight: 160)
            } else {
                Chart(series) { point in
                    BarMark(
                        x: .value("Week", point.date, unit: .weekOfYear),
                        y: .value("Volume (\(units.weight))", point.value)
                    )
                    .foregroundStyle(Color.sleepAccent.gradient)
                    .cornerRadius(6)
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .chartPlotStyle {
                    $0.background(Color.elevatedSurface.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .frame(height: 200)
                .animation(.smooth(duration: 0.35), value: series)
            }
        }
    }

    // MARK: - Consistency Grid (12-week GitHub-style Heatmap)

    private var consistencyGridCard: some View {
        let grid = Analytics.consistencyGrid(dates: workouts.map(\.date), weeks: 12)
        let flatCount = grid.flatMap { $0 }.reduce(0, +)
        let activeDays = grid.flatMap { $0 }.filter { $0 > 0 }.count

        return block(
            "Consistency",
            subtitle: flatCount > 0 ? "\(flatCount) workouts across \(activeDays) active days (12 weeks)" : "Last 12 weeks of logged workouts",
            symbol: "square.grid.3x3.fill",
            palette: .mint
        ) {
            VStack(alignment: .leading, spacing: 10) {
                if grid.isEmpty {
                    Text("No workouts logged yet.")
                        .font(.cardDetail)
                        .foregroundStyle(Color.inkSecondary)
                } else {
                    HStack(alignment: .top, spacing: 4) {
                        ForEach(Array(grid.enumerated()), id: \.offset) { _, week in
                            VStack(spacing: 4) {
                                ForEach(Array(week.enumerated()), id: \.offset) { _, count in
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(heatColor(for: count))
                                        .aspectRatio(1, contentMode: .fit)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                .strokeBorder(count > 0 ? Color.clear : Color.cardBorder.opacity(0.7), lineWidth: 0.5)
                                        )
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("12-week workout consistency grid: \(flatCount) workouts on \(activeDays) active days.")

                    HStack(spacing: 6) {
                        Text("Less")
                            .font(.caption2)
                            .foregroundStyle(Color.inkSecondary)
                        ForEach(0..<4, id: \.self) { level in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(heatColor(for: level))
                                .frame(width: 11, height: 11)
                        }
                        Text("More")
                            .font(.caption2)
                            .foregroundStyle(Color.inkSecondary)
                        Spacer()
                        Text("12 wks")
                            .font(.caption2)
                            .foregroundStyle(Color.inkSecondary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private func heatColor(for count: Int) -> Color {
        switch count {
        case 0: Color.elevatedSurface
        case 1: Color.success.opacity(0.38)
        case 2: Color.success.opacity(0.70)
        default: Color.success
        }
    }

    // MARK: - Strength / Est. 1RM Trend (LineMark + PointMark)

    private var strengthChart: some View {
        let points = chosen.isEmpty ? [] : Analytics.oneRepMaxSeries(inRange, exercise: chosen).map {
            Point(date: $0.date, value: units.show(kg: $0.value))
        }

        return block(
            "Strength (Est. 1RM)",
            subtitle: points.last.map { "Latest \($0.value.clean) \(units.weight) est." } ?? "Epley estimated 1-rep max",
            symbol: "bolt.fill",
            palette: .sunset
        ) {
            if exerciseNames.isEmpty {
                ContentUnavailableView(
                    "No Sets Yet",
                    systemImage: "dumbbell",
                    description: Text("Log sets in Train to track estimated 1-rep max progress.")
                )
                .frame(minHeight: 150)
            } else {
                Picker("Exercise", selection: Binding(get: { chosen }, set: { exercise = $0 })) {
                    ForEach(exerciseNames, id: \.self) { Text($0) }
                }
                .pickerStyle(.menu)

                if points.isEmpty {
                    ContentUnavailableView(
                        "No Data in Range",
                        systemImage: "chart.xyaxis.line",
                        description: Text("Try a wider range to see \(chosen) progress.")
                    )
                    .frame(minHeight: 150)
                } else {
                    Chart(points) { point in
                        AreaMark(
                            x: .value("Date", point.date),
                            y: .value("Est. 1RM", point.value)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.warning.opacity(0.28), Color.warning.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("Est. 1RM", point.value)
                        )
                        .foregroundStyle(Color.warning)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.catmullRom)
                        PointMark(
                            x: .value("Date", point.date),
                            y: .value("Est. 1RM", point.value)
                        )
                        .foregroundStyle(Color.warning)
                        .symbolSize(34)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartPlotStyle {
                        $0.background(Color.elevatedSurface.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .frame(height: 200)
                    .animation(.smooth(duration: 0.35), value: points)
                }
            }
        }
    }

    // MARK: - Weekly Muscle Sets (Horizontal BarMark)

    private var weeklyMuscleCard: some View {
        let rows = Analytics.weeklyMuscleSets(workouts)
        let totalSets = rows.reduce(0) { $0 + $1.sets }

        return block(
            "Weekly Muscle Sets",
            subtitle: totalSets > 0 ? "\(totalSets) working sets in the last 7 days" : "Working sets per muscle group (7 days)",
            symbol: "figure.strengthtraining.traditional",
            palette: .solar
        ) {
            if rows.isEmpty {
                Text("Complete working sets in the last 7 days to see muscle balance.")
                    .font(.cardDetail)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                Chart(rows, id: \.muscle) { row in
                    BarMark(
                        x: .value("Sets", row.sets),
                        y: .value("Muscle", row.muscle)
                    )
                    .foregroundStyle(Color.nutritionAccent.gradient)
                    .cornerRadius(6)
                    .annotation(position: .trailing) {
                        Text("\(row.sets)")
                            .font(.metricCaption)
                            .foregroundStyle(Color.ink)
                            .monospacedDigit()
                    }
                }
                .chartXAxis(.hidden)
                .frame(height: CGFloat(max(rows.count, 1) * 34 + 16))
                .animation(.smooth(duration: 0.35), value: rows.map(\.sets))
            }
        }
    }

    // MARK: - Body Stats (Weight Trend + Measurements)

    private var bodyStatsSection: some View {
        let weightPoints = Analytics.dailyAverages(
            weights.filter { $0.date >= range.start }.map { Point(date: $0.date, value: units.show(kg: $0.kg)) }
        )
        let types = Array(Set(measurements.map(\.type) + [measurement])).sorted()
        let measurePoints = measurements
            .filter { $0.type == measurement && $0.date >= range.start }
            .map { Point(date: $0.date, value: units.show($0.value, type: measurement)) }

        return VStack(spacing: 16) {
            block("Body Weight", subtitle: weightPoints.last.map { "Latest \($0.value.clean) \(units.weight)" }, symbol: "scalemass.fill", palette: .ocean) {
                TrendChart(
                    points: weightPoints,
                    average: Analytics.movingAverage(weightPoints),
                    goal: units.show(kg: profiles.first?.goalWeightKg ?? 0),
                    color: .info
                )
            }

            block("Measurements", symbol: "ruler.fill", palette: .berry) {
                Picker("Measurement", selection: $measurement) {
                    ForEach(types, id: \.self) { Text($0) }
                }
                .pickerStyle(.menu)
                TrendChart(points: measurePoints, color: .healthAccent)
            }
        }
    }

    // MARK: - Health Charts

    private func healthChart(_ title: String, symbol: String, palette: CardPalette, value: (HealthDay) -> Double) -> some View {
        let points = health.filter { $0.date >= range.start && value($0) > 0 }.map { Point(date: $0.date, value: value($0)) }
        return block(title, symbol: symbol, palette: palette) {
            TrendChart(points: points, bars: title != "Resting Heart Rate (bpm)", color: palette.tileColor)
        }
    }

    // MARK: - Personal Records

    private var recordsCard: some View {
        let records = Analytics.personalRecords(workouts)
            .sorted { $0.key < $1.key }

        return block(
            "Personal Records",
            subtitle: records.isEmpty ? nil : "\(records.count) exercises tracked",
            symbol: "trophy.fill",
            palette: .solar
        ) {
            if records.isEmpty {
                Text("Records appear automatically after your first completed set.")
                    .font(.cardDetail)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(records.enumerated()), id: \.element.key) { index, entry in
                        let (name, pr) = entry
                        if index > 0 {
                            Divider().padding(.vertical, 8)
                        }
                        NavigationLink {
                            ExerciseDetailView(name: name)
                        } label: { HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name)
                                    .font(.rowTitle)
                                    .foregroundStyle(Color.ink)
                                if pr.bestWeight > 0 {
                                    Text("Best set \(units.weightText(pr.bestWeight))")
                                        .font(.note)
                                        .foregroundStyle(Color.inkSecondary)
                                        .monospacedDigit()
                                }
                            }
                            Spacer(minLength: 8)
                            if pr.best1RM > 0 {
                                StatusPill(
                                    text: "\(units.weightText(pr.best1RM)) 1RM",
                                    symbol: "medal.fill",
                                    color: .nutritionAccent
                                )
                            }
                        } }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
        }
    }

    // MARK: - Active Goals

    private var goalListCard: some View {
        block("Active Goals", symbol: "target", palette: .mint) {
            if goals.isEmpty {
                Text("Add personal goals from Today > Goals & Badges.")
                    .font(.cardDetail)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                ForEach(goals) { goal in GoalRow(goal: goal) }
            }
        }
    }
}

/// Compact AI Coach summary card (on-device unless the user chose a remote API).
struct AISummaryCard: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("aiSummary") private var text = ""
    @State private var busy = false
    @State private var problem = ""

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.symbol)
                    .foregroundStyle(Color.sleepAccent)
                    .frame(width: 30, height: 30)
                    .background(Color.sleepAccent.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .symbolEffect(.variableColor.iterative, isActive: busy && !reduceMotion)
                    .accessibilityHidden(true)

                Text("AI Coach Summary")
                    .font(.cardTitle)
                    .gradientForeground([Color(hex: 0x818CF8), Color(hex: 0xEC4899)])

                Spacer()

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
                    Label(busy ? "Thinking…" : text.isEmpty ? "Summarize" : "Refresh", systemImage: "wand.and.stars")
                        .font(.badge)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.sleepAccent)
                .foregroundStyle(.white)
                .clipShape(.capsule)
                .disabled(busy)
            }

            if !text.isEmpty {
                Text(text)
                    .font(.cardDetail)
                    .foregroundStyle(Color.ink)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                Text("Get a concise summary of your last 7 days using only your recorded on-device data.")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }

            if !problem.isEmpty {
                Text(problem)
                    .font(.note)
                    .foregroundStyle(Color.critical)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.critical.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [CardPalette.indigo.startColor, CardPalette.indigo.endColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(shape.strokeBorder(Color.sleepAccent.opacity(0.28), lineWidth: 1))
    }
}
