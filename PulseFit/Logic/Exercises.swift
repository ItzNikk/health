import Foundation
import SwiftData

/// Mirrors the exercise types offered by Hevy.
enum ExerciseType: String, CaseIterable, Identifiable, Sendable {
    case weightReps, bodyweightReps, weightedBodyweight, assisted, duration, weightDuration, distanceDuration, weightDistance
    var id: String { rawValue }

    var label: String {
        switch self {
        case .weightReps: "Weight & Reps"
        case .bodyweightReps: "Bodyweight Reps"
        case .weightedBodyweight: "Weighted Bodyweight"
        case .assisted: "Assisted Bodyweight"
        case .duration: "Duration"
        case .weightDuration: "Weight & Duration"
        case .distanceDuration: "Distance & Duration"
        case .weightDistance: "Weight & Distance"
        }
    }

    var usesWeight: Bool { [.weightReps, .weightedBodyweight, .assisted, .weightDuration, .weightDistance].contains(self) }
    var usesReps: Bool { [.weightReps, .bodyweightReps, .weightedBodyweight, .assisted].contains(self) }
    var usesTime: Bool { [.duration, .weightDuration, .distanceDuration].contains(self) }
    var usesDistance: Bool { [.distanceDuration, .weightDistance].contains(self) }

    /// Types chosen for custom exercises. Kept outside SwiftData so the store schema stays unchanged.
    static var custom: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "exerciseTypes") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "exerciseTypes") }
    }

    static func of(_ name: String) -> ExerciseType {
        if let raw = custom[name], let type = ExerciseType(rawValue: raw) { return type }
        return Catalog.exercises.first { $0.name == name }?.type ?? .weightReps
    }
}

extension Int {
    /// 95 -> "1:35"
    var clock: String { String(format: "%d:%02d", self / 60, self % 60) }
}

func parseClock(_ text: String) -> Int? {
    let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
    let total = parts.reduce(0) { $0 * 60 + $1 }
    return total > 0 ? total : nil
}

extension SetLog {
    func summary(_ type: ExerciseType, _ units: Units) -> String {
        var parts: [String] = []
        if type.usesWeight { parts.append((type == .assisted ? "-" : type == .weightedBodyweight ? "+" : "") + units.weightText(kg)) }
        if type.usesReps { parts.append("\(reps) reps") }
        if type.usesDistance { parts.append("\((meters ?? 0).clean) m") }
        if type.usesTime { parts.append((seconds ?? 0).clock) }
        return parts.joined(separator: " × ")
    }
}

/// Moves history onto the Hevy-style exercise names, once.
@MainActor
enum ExerciseRename {
    static func run(_ context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: "renamedExercises") else { return }
        let custom = Set(context.all(CustomExercise.self).map(\.name))
        func update(_ list: [ExerciseLog]) -> [ExerciseLog] {
            list.map { old in
                var e = old
                guard !custom.contains(e.name) else { return e }
                if let new = Catalog.renames[e.name] {
                    // Old plank sets stored seconds as reps.
                    if e.name == "Plank (seconds as reps)" {
                        e.sets = e.sets.map { var s = $0; s.seconds = s.reps; s.reps = 0; return s }
                    }
                    e.name = new
                }
                if let info = Catalog.exercises.first(where: { $0.name == e.name }) { e.muscle = info.muscle }
                return e
            }
        }
        for w in context.all(Workout.self) { w.exercises = update(w.exercises) }
        for r in context.all(Routine.self) { r.exercises = update(r.exercises) }
        for g in context.all(Goal.self) { if let new = Catalog.renames[g.exercise] { g.exercise = new } }
        if (try? context.save()) != nil { UserDefaults.standard.set(true, forKey: "renamedExercises") }
    }
}
