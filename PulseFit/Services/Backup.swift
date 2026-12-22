import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Versioned JSON backup. Restore merges by record id and never deletes anything.
struct BackupFile: Codable {
    var format = "pulsefit-backup"
    var version = 2
    var created = Date.now
    var profile: ProfileDTO?
    var weights: [WeightDTO] = []
    var measurements: [MeasureDTO] = []
    var photos: [PhotoDTO] = []
    var routines: [RoutineDTO] = []
    var workouts: [WorkoutDTO] = []
    var food: [FoodDTO] = []
    var water: [WaterDTO] = []
    var goals: [GoalDTO] = []
    var threads: [ThreadDTO] = []
    var messages: [MessageDTO] = []
    var reports: [ReportDTO] = []
    var health: [HealthDTO] = []
    var customExercises: [CustomExerciseDTO] = []
    var exerciseTypes: [String: String]?

    struct ProfileDTO: Codable {
        var name, sex, activity, focus, equipment, dashboard: String
        var birth: Date
        var height, goal, steps, water, calories, protein, carbs, fat: Double
        var perWeek: Int
        var metric: Bool
    }
    struct WeightDTO: Codable { var id: UUID; var date: Date; var kg: Double; var note, externalID: String }
    struct MeasureDTO: Codable { var id: UUID; var date: Date; var type: String; var value: Double; var note, externalID: String }
    struct PhotoDTO: Codable { var id: UUID; var date: Date; var data: Data }
    struct RoutineDTO: Codable {
        var id: UUID; var name: String; var exercises: [ExerciseLog]
        var order: Int?
        var notes: String?
    }
    struct WorkoutDTO: Codable {
        var id: UUID; var date: Date; var name, kind: String; var minutes, distance, calories: Double
        var notes: String; var exercises: [ExerciseLog]; var externalID: String
        var source: String?
    }
    struct FoodDTO: Codable { var id: UUID; var date: Date; var meal, name: String; var kcal, protein, carbs, fat: Double }
    struct WaterDTO: Codable { var id: UUID; var date: Date; var ml: Double }
    struct GoalDTO: Codable { var id: UUID; var title, kind: String; var target: Double; var exercise: String; var created: Date; var achieved: Date? }
    struct ThreadDTO: Codable { var id: UUID; var title: String; var created: Date }
    struct MessageDTO: Codable { var id, threadID: UUID; var date: Date; var isUser: Bool; var text, usage: String }
    struct ReportDTO: Codable { var id: UUID; var date: Date; var title, summary: String; var pdf: Data }
    struct HealthDTO: Codable { var date: Date; var values: [Double] }
    struct CustomExerciseDTO: Codable {
        var id: UUID; var name, muscle, equipment, notes: String; var isBodyweight: Bool; var created: Date
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(String.self, forKey: .format) ?? "pulsefit-backup"
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? .now
        profile = try c.decodeIfPresent(ProfileDTO.self, forKey: .profile)
        weights = try c.decodeIfPresent([WeightDTO].self, forKey: .weights) ?? []
        measurements = try c.decodeIfPresent([MeasureDTO].self, forKey: .measurements) ?? []
        photos = try c.decodeIfPresent([PhotoDTO].self, forKey: .photos) ?? []
        routines = try c.decodeIfPresent([RoutineDTO].self, forKey: .routines) ?? []
        workouts = try c.decodeIfPresent([WorkoutDTO].self, forKey: .workouts) ?? []
        food = try c.decodeIfPresent([FoodDTO].self, forKey: .food) ?? []
        water = try c.decodeIfPresent([WaterDTO].self, forKey: .water) ?? []
        goals = try c.decodeIfPresent([GoalDTO].self, forKey: .goals) ?? []
        threads = try c.decodeIfPresent([ThreadDTO].self, forKey: .threads) ?? []
        messages = try c.decodeIfPresent([MessageDTO].self, forKey: .messages) ?? []
        reports = try c.decodeIfPresent([ReportDTO].self, forKey: .reports) ?? []
        health = try c.decodeIfPresent([HealthDTO].self, forKey: .health) ?? []
        customExercises = try c.decodeIfPresent([CustomExerciseDTO].self, forKey: .customExercises) ?? []
    }
}

enum BackupError: LocalizedError {
    case notABackup, newer, tooLarge
    var errorDescription: String? {
        switch self {
        case .notABackup: "This file is not a valid PulseFit backup."
        case .newer: "This backup was made by a newer app version. Update the app first."
        case .tooLarge: "This file is too large to be a PulseFit backup."
        }
    }
}

enum Backup {
    static func make(_ c: ModelContext) -> BackupFile {
        var f = BackupFile()
        if let p = c.all(Profile.self).first {
            f.profile = .init(name: p.name, sex: p.sex, activity: p.activityLevel, focus: p.focus, equipment: p.equipment, dashboard: p.dashboard,
                              birth: p.birthDate, height: p.heightCm, goal: p.goalWeightKg, steps: p.stepGoal, water: p.waterGoalMl,
                              calories: p.calorieGoal, protein: p.proteinGoal, carbs: p.carbGoal, fat: p.fatGoal, perWeek: p.workoutsPerWeek, metric: p.metric)
        }
        f.weights = c.all(WeightEntry.self).map { .init(id: $0.id, date: $0.date, kg: $0.kg, note: $0.note, externalID: $0.externalID) }
        f.measurements = c.all(MeasurementEntry.self).map { .init(id: $0.id, date: $0.date, type: $0.type, value: $0.value, note: $0.note, externalID: $0.externalID) }
        f.photos = c.all(ProgressPhoto.self).map { .init(id: $0.id, date: $0.date, data: $0.data) }
        f.routines = c.all(Routine.self).map { .init(id: $0.id, name: $0.name, exercises: $0.exercises, order: $0.order, notes: $0.notes) }
        f.workouts = c.all(Workout.self).map { .init(id: $0.id, date: $0.date, name: $0.name, kind: $0.kind, minutes: $0.minutes, distance: $0.distanceKm,
                                                     calories: $0.calories, notes: $0.notes, exercises: $0.exercises, externalID: $0.externalID, source: $0.source) }
        f.food = c.all(FoodEntry.self).map { .init(id: $0.id, date: $0.date, meal: $0.meal, name: $0.name, kcal: $0.kcal, protein: $0.protein, carbs: $0.carbs, fat: $0.fat) }
        f.water = c.all(WaterEntry.self).map { .init(id: $0.id, date: $0.date, ml: $0.ml) }
        f.goals = c.all(Goal.self).map { .init(id: $0.id, title: $0.title, kind: $0.kind, target: $0.target, exercise: $0.exercise, created: $0.created, achieved: $0.achieved) }
        f.threads = c.all(ChatThread.self).map { .init(id: $0.id, title: $0.title, created: $0.created) }
        f.messages = c.all(ChatMessage.self).map { .init(id: $0.id, threadID: $0.threadID, date: $0.date, isUser: $0.isUser, text: $0.text, usage: $0.usage) }
        f.reports = c.all(SavedReport.self).map { .init(id: $0.id, date: $0.date, title: $0.title, summary: $0.summary, pdf: $0.pdf) }
        f.health = c.all(HealthDay.self).map { .init(date: $0.date, values: [$0.steps, $0.distanceKm, $0.activeKcal, $0.restingKcal, $0.exerciseMin, $0.sleepHours, $0.heartRate, $0.restingHR]) }
        f.customExercises = c.all(CustomExercise.self).map {
            .init(id: $0.id, name: $0.name, muscle: $0.muscle, equipment: $0.equipment, notes: $0.notes, isBodyweight: $0.isBodyweight, created: $0.created)
        }
        f.exerciseTypes = ExerciseType.custom
        return f
    }

    static func routinesOnly(_ c: ModelContext) -> BackupFile {
        let full = make(c)
        var f = BackupFile()
        f.routines = full.routines; f.customExercises = full.customExercises; f.exerciseTypes = full.exerciseTypes
        return f
    }

    /// Hevy's CSV column layout, readable by this app and by tools that accept Hevy exports.
    static func hevyCSV(_ c: ModelContext) -> String {
        var rows = [["title", "start_time", "end_time", "description", "exercise_title", "superset_id", "exercise_notes",
                     "set_index", "set_type", "weight_kg", "reps", "distance_km", "duration_seconds", "rpe"]]
        for w in c.all(Workout.self).sorted(by: { $0.date > $1.date }) {
            let start = w.date.formatted(.iso8601), end = w.date.addingTimeInterval(w.minutes * 60).formatted(.iso8601)
            for e in w.exercises {
                for (index, set) in e.sets.filter(\.done).enumerated() {
                    let type = switch set.type {
                    case .warmup: "warmup"
                    case .working: "normal"
                    case .drop: "dropset"
                    case .failure: "failure"
                    }
                    rows.append([w.name, start, end, w.notes, e.name, e.supersetGroup.map(String.init) ?? "", e.notes,
                                 String(index), type, set.kg > 0 ? String(set.kg) : "", set.reps > 0 ? String(set.reps) : "",
                                 set.meters.map { String($0 / 1000) } ?? "", set.seconds.map(String.init) ?? "",
                                 set.rpe.map { String($0) } ?? ""])
                }
            }
        }
        return csv(rows)
    }

    static func decode(_ data: Data) throws -> BackupFile {
        guard data.count < 500_000_000 else { throw BackupError.tooLarge }
        struct Header: Codable { var format: String; var version: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.format == "pulsefit-backup" else { throw BackupError.notABackup }
        guard header.version <= 2 else { throw BackupError.newer }
        do { return try JSONDecoder().decode(BackupFile.self, from: data) } catch { throw BackupError.notABackup }
    }

    static func restore(from url: URL, into context: ModelContext) throws -> Int {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return try apply(decode(Data(contentsOf: url)), into: context)
    }

    /// Everything is decoded and validated before the first insert.
    static func apply(_ f: BackupFile, into c: ModelContext) throws -> Int {
        var added = 0
        func insert<T: PersistentModel>(_ model: T) { c.insert(model); added += 1 }

        var ids = Set(c.all(WeightEntry.self).map(\.id))
        for d in f.weights where ids.insert(d.id).inserted {
            let m = WeightEntry(date: d.date, kg: d.kg, note: d.note, externalID: d.externalID); m.id = d.id; insert(m)
        }
        ids = Set(c.all(MeasurementEntry.self).map(\.id))
        for d in f.measurements where ids.insert(d.id).inserted {
            let m = MeasurementEntry(date: d.date, type: d.type, value: d.value, note: d.note, externalID: d.externalID); m.id = d.id; insert(m)
        }
        ids = Set(c.all(ProgressPhoto.self).map(\.id))
        for d in f.photos where ids.insert(d.id).inserted { let m = ProgressPhoto(date: d.date, data: d.data); m.id = d.id; insert(m) }
        ids = Set(c.all(Routine.self).map(\.id))
        for d in f.routines where ids.insert(d.id).inserted {
            let m = Routine(name: d.name, exercises: d.exercises, order: d.order ?? 0, notes: d.notes ?? ""); m.id = d.id; insert(m)
        }
        ids = Set(c.all(Workout.self).map(\.id))
        for d in f.workouts where ids.insert(d.id).inserted {
            let m = Workout(date: d.date, name: d.name, kind: d.kind, minutes: d.minutes, distanceKm: d.distance, calories: d.calories,
                            notes: d.notes, exercises: d.exercises, externalID: d.externalID, source: d.source ?? "pulsefit"); m.id = d.id; insert(m)
        }
        ids = Set(c.all(FoodEntry.self).map(\.id))
        for d in f.food where ids.insert(d.id).inserted {
            let m = FoodEntry(date: d.date, meal: d.meal, name: d.name, kcal: d.kcal, protein: d.protein, carbs: d.carbs, fat: d.fat); m.id = d.id; insert(m)
        }
        ids = Set(c.all(WaterEntry.self).map(\.id))
        for d in f.water where ids.insert(d.id).inserted { let m = WaterEntry(date: d.date, ml: d.ml); m.id = d.id; insert(m) }
        ids = Set(c.all(Goal.self).map(\.id))
        for d in f.goals where ids.insert(d.id).inserted {
            let m = Goal(title: d.title, kind: d.kind, target: d.target, exercise: d.exercise); m.id = d.id; m.created = d.created; m.achieved = d.achieved; insert(m)
        }
        ids = Set(c.all(ChatThread.self).map(\.id))
        for d in f.threads where ids.insert(d.id).inserted { let m = ChatThread(); m.id = d.id; m.title = d.title; m.created = d.created; insert(m) }
        ids = Set(c.all(ChatMessage.self).map(\.id))
        for d in f.messages where ids.insert(d.id).inserted {
            let m = ChatMessage(threadID: d.threadID, isUser: d.isUser, text: d.text, usage: d.usage); m.id = d.id; m.date = d.date; insert(m)
        }
        ids = Set(c.all(SavedReport.self).map(\.id))
        for d in f.reports where ids.insert(d.id).inserted {
            let m = SavedReport(title: d.title, summary: d.summary, pdf: d.pdf); m.id = d.id; m.date = d.date; insert(m)
        }
        ids = Set(c.all(CustomExercise.self).map(\.id))
        for d in f.customExercises where ids.insert(d.id).inserted {
            let m = CustomExercise(id: d.id, name: d.name, muscle: d.muscle, equipment: d.equipment,
                                   notes: d.notes, isBodyweight: d.isBodyweight, created: d.created)
            insert(m)
        }
        if let types = f.exerciseTypes { ExerciseType.custom.merge(types) { current, _ in current } }
        var days = Set(c.all(HealthDay.self).map(\.date))
        for d in f.health where d.values.count == 8 && days.insert(d.date).inserted {
            let m = HealthDay(date: d.date)
            m.steps = d.values[0]; m.distanceKm = d.values[1]; m.activeKcal = d.values[2]; m.restingKcal = d.values[3]
            m.exerciseMin = d.values[4]; m.sleepHours = d.values[5]; m.heartRate = d.values[6]; m.restingHR = d.values[7]
            insert(m)
        }
        if let p = f.profile {
            let m = c.profile()
            if !m.onboarded {
                m.name = p.name; m.sex = p.sex; m.activityLevel = p.activity; m.focus = p.focus; m.equipment = p.equipment; m.dashboard = p.dashboard
                m.birthDate = p.birth; m.heightCm = p.height; m.goalWeightKg = p.goal; m.stepGoal = p.steps; m.waterGoalMl = p.water
                m.calorieGoal = p.calories; m.proteinGoal = p.protein; m.carbGoal = p.carbs; m.fatGoal = p.fat
                m.workoutsPerWeek = p.perWeek; m.metric = p.metric; m.onboarded = true
            }
        }
        do { try c.save() } catch { c.rollback(); throw error }
        return added
    }

    static func csv(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map { cell in
                // Leading formula characters are neutralised for spreadsheet apps.
                let safe = cell.first.map { "=+@".contains($0) } == true ? "'" + cell : cell
                return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            }.joined(separator: ",")
        }.joined(separator: "\r\n")
    }

    static func allCSV(_ c: ModelContext) -> String {
        let d = { (date: Date) in date.formatted(.iso8601) }
        var rows = [["type", "date", "name", "value", "unit", "details"]]
        rows += c.all(WeightEntry.self).map { ["weight", d($0.date), "", $0.kg.plain, "kg", $0.note] }
        rows += c.all(MeasurementEntry.self).map { (m: MeasurementEntry) -> [String] in ["measurement", d(m.date), m.type, m.value.plain, m.type == "Body fat" ? "%" : m.type == "Muscle mass" ? "kg" : "cm", m.note] }
        rows += c.all(Workout.self).map { (w: Workout) -> [String] in
            let lifts: [String] = w.exercises.map { (e: ExerciseLog) -> String in
                let sets: [String] = e.sets.filter(\.done).map { "\($0.reps)x\($0.kg.plain)kg" }
                return "\(e.name): " + sets.joined(separator: " ")
            }
            return ["workout", d(w.date), w.name, w.minutes.plain, "min", lifts.joined(separator: "; ")]
        }
        return csv(rows)
    }
}

struct ExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .pdf] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
