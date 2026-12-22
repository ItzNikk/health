import SwiftUI
import SwiftData
import Charts

struct StatisticsView: View {
    var body: some View {
        List {
            Section("Advanced statistics") {
                row("Set count per muscle group", "Sets logged for each muscle group", "chart.bar") { MuscleStatsView(mode: .sets) }
                row("Muscle distribution (Chart)", "Current vs previous period", "pentagon") { MuscleStatsView(mode: .compare) }
                row("Muscle distribution (Heat map)", "Muscles worked this week", "figure") { MuscleStatsView(mode: .heat) }
                row("Main exercises", "What you do most often", "list.number") { MainExercisesView() }
                row("Monthly report", "Recap of each month", "doc.text") { MonthlyReportView() }
                row("Body and health trends", "Weight, measurements and activity", "waveform.path.ecg") { InsightsView() }
            }
        }
        .pulseScreen()
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row<D: View>(_ title: String, _ detail: String, _ symbol: String, @ViewBuilder to destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) {
            Label {
                VStack(alignment: .leading) {
                    Text(title)
                    Text(detail).font(.footnote).foregroundStyle(Color.inkSecondary)
                }
            } icon: { Image(systemName: symbol) }
        }
        .listRowBackground(Color.clear)
    }
}

struct MuscleStatsView: View {
    enum Mode { case sets, compare, heat }
    let mode: Mode
    @Query private var workouts: [Workout]
    @State private var days = 30

    private func counts(from: Int, to: Int) -> [String: Int] {
        let newest = Date.now.addingTimeInterval(-Double(to) * Analytics.day)
        let oldest = Date.now.addingTimeInterval(-Double(from) * Analytics.day)
        var result: [String: Int] = [:]
        for exercise in workouts.filter({ $0.date > oldest && $0.date <= newest }).flatMap(\.exercises) {
            result[exercise.muscle, default: 0] += Analytics.workingSets(exercise.sets).count
        }
        return result
    }

    var body: some View {
        let span = mode == .heat ? 7 : days
        let current = counts(from: span, to: 0)
        let previous = counts(from: span * 2, to: span)
        let muscles = Catalog.muscles.filter { (current[$0] ?? 0) + (mode == .compare ? previous[$0] ?? 0 : 0) > 0 }
        let top = max(current.values.max() ?? 1, 1)
        List {
            if mode != .heat {
                Picker("Period", selection: $days) {
                    Text("7 days").tag(7); Text("30 days").tag(30); Text("3 months").tag(90); Text("Year").tag(365)
                }
                .pickerStyle(.segmented)
            }
            if mode == .heat {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))]) {
                    ForEach(Catalog.muscles.filter { $0 != "Other" }, id: \.self) { muscle in
                        let count = current[muscle] ?? 0
                        VStack {
                            Text(muscle).font(.caption).lineLimit(1)
                            Text("\(count)").font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(Color.brand.opacity(0.08 + 0.8 * Double(count) / Double(top)), in: .rect(cornerRadius: 10))
                    }
                }
            } else if muscles.isEmpty {
                ContentUnavailableView("No Sets In This Period", systemImage: "chart.bar")
            } else {
                Chart {
                    ForEach(muscles, id: \.self) { muscle in
                        BarMark(x: .value("Sets", current[muscle] ?? 0), y: .value("Muscle", muscle))
                            .position(by: .value("Period", "Current"))
                            .foregroundStyle(by: .value("Period", "Current"))
                        if mode == .compare {
                            BarMark(x: .value("Sets", previous[muscle] ?? 0), y: .value("Muscle", muscle))
                                .position(by: .value("Period", "Previous"))
                                .foregroundStyle(by: .value("Period", "Previous"))
                        }
                    }
                }
                .frame(height: CGFloat(muscles.count) * (mode == .compare ? 48 : 32) + 50)
                ForEach(muscles, id: \.self) { LabeledContent($0, value: "\(current[$0] ?? 0) sets") }
            }
        }
        .pulseScreen()
        .navigationTitle(mode == .sets ? "Sets per muscle" : "Muscle distribution")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MainExercisesView: View {
    @Query private var workouts: [Workout]

    var body: some View {
        let counts = exerciseCounts()
        List(counts, id: \.key) { entry in
            NavigationLink {
                ExerciseDetailView(name: entry.key)
            } label: {
                HStack(spacing: 12) {
                    InitialsCircle(name: entry.key)
                    VStack(alignment: .leading) {
                        Text(entry.key)
                        Text("\(entry.value) times").font(.footnote).foregroundStyle(Color.inkSecondary)
                    }
                }
            }
        }
        .pulseScreen()
        .navigationTitle("Main exercises")
    }

    private func exerciseCounts() -> [(key: String, value: Int)] {
        var counts: [String: Int] = [:]
        for workout in workouts {
            for exercise in workout.exercises {
                counts[exercise.name, default: 0] += 1
            }
        }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    }
}

struct MonthlyReportView: View {
    @Query private var profiles: [Profile]
    @Query private var workouts: [Workout]

    var body: some View {
        let units = Units(metric: profiles.first?.metric ?? true)
        let months = Dictionary(grouping: workouts) { Calendar.current.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .sorted { $0.key > $1.key }
        List(months, id: \.key) { month, items in
            Section(month.formatted(.dateTime.month(.wide).year())) {
                LabeledContent("Workouts", value: "\(items.count)")
                LabeledContent("Hours", value: (items.reduce(0) { $0 + $1.minutes } / 60).clean)
                LabeledContent("Volume", value: units.weightText(items.reduce(0) { $0 + Analytics.volume($1.exercises) }))
                LabeledContent("Sets", value: "\(items.flatMap(\.exercises).reduce(0) { $0 + Analytics.workingSets($1.sets).count })")
            }
        }
        .pulseScreen()
        .navigationTitle("Monthly report")
    }
}
