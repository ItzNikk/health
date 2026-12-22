import SwiftUI
import SwiftData
import Charts

struct ExerciseRef: Identifiable {
    let name: String
    var id: String { name }
}

struct ExerciseDetailView: View {
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query private var customs: [CustomExercise]
    let name: String
    @State private var metric = "Best set"
    @State private var tab = "Summary"

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var type: ExerciseType { .of(name) }

    private var sessions: [(workout: Workout, sets: [SetLog])] {
        workouts.compactMap { w in
            let sets = w.exercises.filter { $0.name == name }.flatMap(\.sets).filter(\.done)
            return sets.isEmpty ? nil : (w, sets)
        }
    }

    private var metrics: [String] {
        if type.usesReps && type.usesWeight { return ["Best set", "Est. 1RM", "Volume", "Reps"] }
        if type.usesReps { return ["Reps"] }
        if type.usesDistance { return ["Distance", "Time"] }
        return type.usesWeight ? ["Best set", "Time"] : ["Time"]
    }

    private func value(_ sets: [SetLog], _ metric: String) -> Double {
        let working = sets.filter { $0.type != .warmup }
        switch metric {
        case "Est. 1RM": return units.show(kg: working.map { Analytics.oneRepMax(kg: $0.kg, reps: $0.reps) }.max() ?? 0)
        case "Volume": return units.show(kg: working.reduce(0) { $0 + $1.kg * Double($1.reps) })
        case "Reps": return Double(working.reduce(0) { $0 + $1.reps })
        case "Time": return Double(working.compactMap(\.seconds).max() ?? 0)
        case "Distance": return working.compactMap(\.meters).max() ?? 0
        default: return units.show(kg: working.map(\.kg).max() ?? 0)
        }
    }

    var body: some View {
        let all = sessions
        let selected = metrics.contains(metric) ? metric : metrics[0]
        List {
            Picker("View", selection: $tab) {
                Text("Summary").tag("Summary")
                Text("History").tag("History")
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            if tab == "Summary" { Section {
                if let file = Catalog.images[name], let image = UIImage(named: file) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 220)
                }
                if let info = Catalog.exercises.first(where: { $0.name == name }) {
                    LabeledContent("Muscle", value: info.muscle)
                    LabeledContent("Equipment", value: info.equipment)
                } else if let custom = customs.first(where: { $0.name == name }) {
                    LabeledContent("Muscle", value: custom.muscle)
                    LabeledContent("Equipment", value: custom.equipment)
                    if !custom.notes.isEmpty { Text(custom.notes) }
                }
                LabeledContent("Type", value: type.label)
            } }
            if all.isEmpty {
                ContentUnavailableView("No History Yet", systemImage: "chart.xyaxis.line")
            } else if tab == "Summary" {
                Section("Progress") {
                    Picker("Metric", selection: $metric) {
                        ForEach(metrics, id: \.self) { Text($0).tag($0) }
                    }
                    Chart(all.reversed(), id: \.workout.id) { item in
                        LineMark(x: .value("Date", item.workout.date), y: .value(selected, value(item.sets, selected)))
                        PointMark(x: .value("Date", item.workout.date), y: .value(selected, value(item.sets, selected)))
                    }
                    .frame(height: 200)
                }
                Section("Personal Records") {
                    ForEach(metrics, id: \.self) { item in
                        let best = all.map { value($0.sets, item) }.max() ?? 0
                        let unit = ["Best set", "Est. 1RM", "Volume"].contains(item) ? units.weight : item == "Distance" ? "m" : ""
                        LabeledContent(item, value: item == "Time" ? Int(best).clock : "\(best.clean) \(unit)")
                    }
                }
            } else {
                Section("History") {
                    ForEach(all, id: \.workout.id) { item in
                        NavigationLink {
                            WorkoutDetail(workout: item.workout)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.workout.name).font(.rowTitle)
                                Text(item.workout.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.note).foregroundStyle(Color.inkSecondary)
                                ForEach(item.sets) { Text($0.summary(type, units)).font(.caption.monospacedDigit()) }
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .pulseScreen()
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// For screens presented over an editor.
struct ExerciseDetailSheet: View {
    let name: String
    var body: some View {
        NavigationStack { ExerciseDetailView(name: name).closeButton() }
    }
}
