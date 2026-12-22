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
            } else if mode == .compare {
                let currentHex = hexBuckets(from: current)
                let previousHex = hexBuckets(from: previous)
                Section {
                    MuscleHexagonChart(current: currentHex, previous: previousHex)
                        .frame(height: 310)
                        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                }
                Section("By muscle group") {
                    ForEach(muscles, id: \.self) { muscle in
                        HStack {
                            Text(muscle)
                            Spacer()
                            if let prev = previous[muscle], prev > 0 {
                                Text("prev \(prev)")
                                    .font(.caption)
                                    .foregroundStyle(Color.inkSecondary)
                            }
                            Text("\(current[muscle] ?? 0) sets")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                    }
                }
            } else {
                Chart {
                    ForEach(muscles, id: \.self) { muscle in
                        BarMark(x: .value("Sets", current[muscle] ?? 0), y: .value("Muscle", muscle))
                            .foregroundStyle(Color.brand)
                    }
                }
                .frame(height: CGFloat(muscles.count) * 32 + 50)
                ForEach(muscles, id: \.self) { LabeledContent($0, value: "\(current[$0] ?? 0) sets") }
            }
        }
        .pulseScreen()
        .navigationTitle(mode == .sets ? "Sets per muscle" : "Muscle distribution")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func hexBuckets(from raw: [String: Int]) -> [String: Int] {
        var result: [String: Int] = [
            "Chest": 0, "Back": 0, "Shoulders": 0, "Arms": 0, "Core": 0, "Legs": 0
        ]
        for (muscle, sets) in raw {
            let m = muscle.lowercased()
            if m.contains("chest") {
                result["Chest", default: 0] += sets
            } else if m.contains("back") || m.contains("lat") || m.contains("trap") {
                result["Back", default: 0] += sets
            } else if m.contains("shoulder") || m.contains("delt") {
                result["Shoulders", default: 0] += sets
            } else if m.contains("bicep") || m.contains("tricep") || m.contains("arm") || m.contains("forearm") {
                result["Arms", default: 0] += sets
            } else if m.contains("core") || m.contains("ab") || m.contains("oblique") {
                result["Core", default: 0] += sets
            } else if m.contains("leg") || m.contains("quad") || m.contains("hamstring") || m.contains("glute") || m.contains("calf") || m.contains("calves") {
                result["Legs", default: 0] += sets
            }
        }
        return result
    }
}

/// Hevy-style hexagonal radar chart comparing current vs previous period muscle distribution.
struct MuscleHexagonChart: View {
    let current: [String: Int]
    let previous: [String: Int]

    private let axes = ["Chest", "Back", "Shoulders", "Arms", "Core", "Legs"]

    var body: some View {
        let maxVal = max(
            axes.map { current[$0] ?? 0 }.max() ?? 0,
            axes.map { previous[$0] ?? 0 }.max() ?? 0,
            1
        )
        VStack(spacing: 14) {
            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let radius = size * 0.34

                ZStack {
                    // Concentric hexagonal grid rings
                    ForEach([0.25, 0.5, 0.75, 1.0], id: \.self) { level in
                        polygonPath(center: center, radius: radius * level, ratios: Array(repeating: 1.0, count: 6))
                            .stroke(Color.cardBorder.opacity(level == 1.0 ? 0.9 : 0.45), lineWidth: 1)
                    }

                    // Radial spokes
                    ForEach(0..<6, id: \.self) { i in
                        let pt = vertex(center: center, radius: radius, index: i, count: 6)
                        Path { p in
                            p.move(to: center)
                            p.addLine(to: pt)
                        }
                        .stroke(Color.cardBorder.opacity(0.4), lineWidth: 1)
                    }

                    // Previous period overlay polygon
                    let prevRatios = axes.map { Double(previous[$0] ?? 0) / Double(maxVal) }
                    if prevRatios.contains(where: { $0 > 0 }) {
                        let prevPath = polygonPath(center: center, radius: radius, ratios: prevRatios)
                        prevPath.fill(Color.inkSecondary.opacity(0.14))
                        prevPath.stroke(Color.inkSecondary.opacity(0.65), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }

                    // Current period bright polygon
                    let currRatios = axes.map { Double(current[$0] ?? 0) / Double(maxVal) }
                    let currPath = polygonPath(center: center, radius: radius, ratios: currRatios)
                    currPath.fill(Color.brand.opacity(0.28))
                    currPath.stroke(Color.brand, lineWidth: 2.2)

                    // Vertex dots for current period
                    ForEach(0..<6, id: \.self) { i in
                        let ratio = max(currRatios[i], 0.0)
                        if ratio > 0 {
                            let pt = vertex(center: center, radius: radius * ratio, index: i, count: 6)
                            Circle()
                                .fill(Color.brand)
                                .frame(width: 7, height: 7)
                                .overlay(Circle().stroke(Color.surface, lineWidth: 1.5))
                                .position(pt)
                        }
                    }

                    // Axis labels + set counts
                    ForEach(0..<6, id: \.self) { i in
                        let labelPt = vertex(center: center, radius: radius + 30, index: i, count: 6)
                        let axis = axes[i]
                        VStack(spacing: 1) {
                            Text(axis)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.ink)
                            Text("\(current[axis] ?? 0)")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(Color.brand)
                        }
                        .position(labelPt)
                    }
                }
            }

            HStack(spacing: 18) {
                legendItem(color: .brand, label: "Current", dashed: false)
                legendItem(color: .inkSecondary, label: "Previous", dashed: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Muscle distribution hexagon chart. " + axes.map { "\($0): \(current[$0] ?? 0) sets" }.joined(separator: ", "))
    }

    private func legendItem(color: Color, label: String, dashed: Bool) -> some View {
        HStack(spacing: 6) {
            if dashed {
                Rectangle()
                    .stroke(color, style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
                    .frame(width: 14, height: 2)
            } else {
                Capsule().fill(color).frame(width: 14, height: 4)
            }
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(Color.inkSecondary)
        }
    }

    private func vertex(center: CGPoint, radius: CGFloat, index: Int, count: Int) -> CGPoint {
        let angle = (Double(index) / Double(count)) * 2.0 * .pi - (.pi / 2.0)
        return CGPoint(
            x: center.x + CGFloat(cos(angle)) * radius,
            y: center.y + CGFloat(sin(angle)) * radius
        )
    }

    private func polygonPath(center: CGPoint, radius: CGFloat, ratios: [Double]) -> Path {
        var path = Path()
        for (i, ratio) in ratios.enumerated() {
            let pt = vertex(center: center, radius: radius * CGFloat(max(ratio, 0)), index: i, count: ratios.count)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        return path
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
