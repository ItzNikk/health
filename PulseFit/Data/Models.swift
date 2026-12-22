import Foundation
import SwiftData

// Version 1 of the schema. To change it: copy these models into SchemaV2,
// add it to MigrationPlan with a stage. Never delete the store.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Profile.self, WeightEntry.self, MeasurementEntry.self, ProgressPhoto.self, Routine.self, Workout.self,
         FoodEntry.self, WaterEntry.self, Goal.self, ChatThread.self, ChatMessage.self, SavedReport.self, HealthDay.self]
    }

    @Model final class Profile {
        var name = ""
        var sex = "Prefer not to say"
        var birthDate = Date(timeIntervalSince1970: 631152000)
        var heightCm = 0.0
        var goalWeightKg = 0.0
        var activityLevel = "Moderate"
        var focus = "Stay fit"
        var equipment = "Full gym"
        var stepGoal = 8000.0
        var waterGoalMl = 2500.0
        var calorieGoal = 2200.0
        var proteinGoal = 120.0
        var carbGoal = 250.0
        var fatGoal = 70.0
        var workoutsPerWeek = 3
        var metric = true
        var dashboard = "weight,today,activity,streak,week,suggestions"
        var onboarded = false
        init() {}
    }

    @Model final class WeightEntry {
        var id = UUID()
        var date = Date()
        var kg = 0.0
        var note = ""
        var externalID = ""
        init(date: Date = .now, kg: Double, note: String = "", externalID: String = "") {
            self.date = date; self.kg = kg; self.note = note; self.externalID = externalID
        }
    }

    /// Lengths are stored in cm, masses in kg, body fat in percent.
    @Model final class MeasurementEntry {
        var id = UUID()
        var date = Date()
        var type = ""
        var value = 0.0
        var note = ""
        var externalID = ""
        init(date: Date = .now, type: String, value: Double, note: String = "", externalID: String = "") {
            self.date = date; self.type = type; self.value = value; self.note = note; self.externalID = externalID
        }
    }

    @Model final class ProgressPhoto {
        var id = UUID()
        var date = Date()
        @Attribute(.externalStorage) var data = Data()
        init(date: Date = .now, data: Data) { self.date = date; self.data = data }
    }

    @Model final class Routine {
        var id = UUID()
        var name = ""
        var exercises: [ExerciseLog] = []
        init(name: String, exercises: [ExerciseLog]) { self.name = name; self.exercises = exercises }
    }

    @Model final class Workout {
        var id = UUID()
        var date = Date()
        var name = ""
        var kind = "Strength"
        var minutes = 0.0
        var distanceKm = 0.0
        var calories = 0.0
        var notes = ""
        var exercises: [ExerciseLog] = []
        var externalID = ""
        init(date: Date = .now, name: String, kind: String, minutes: Double, distanceKm: Double = 0, calories: Double = 0,
             notes: String = "", exercises: [ExerciseLog] = [], externalID: String = "") {
            self.date = date; self.name = name; self.kind = kind; self.minutes = minutes; self.distanceKm = distanceKm
            self.calories = calories; self.notes = notes; self.exercises = exercises; self.externalID = externalID
        }
    }

    @Model final class FoodEntry {
        var id = UUID()
        var date = Date()
        var meal = "Snack"
        var name = ""
        var kcal = 0.0
        var protein = 0.0
        var carbs = 0.0
        var fat = 0.0
        init(date: Date = .now, meal: String, name: String, kcal: Double, protein: Double, carbs: Double, fat: Double) {
            self.date = date; self.meal = meal; self.name = name; self.kcal = kcal
            self.protein = protein; self.carbs = carbs; self.fat = fat
        }
    }

    @Model final class WaterEntry {
        var id = UUID()
        var date = Date()
        var ml = 0.0
        init(date: Date = .now, ml: Double) { self.date = date; self.ml = ml }
    }

    /// kind: weight, strength, frequency, steps, water, custom
    @Model final class Goal {
        var id = UUID()
        var title = ""
        var kind = "custom"
        var target = 0.0
        var exercise = ""
        var created = Date()
        var achieved: Date?
        init(title: String, kind: String, target: Double, exercise: String = "") {
            self.title = title; self.kind = kind; self.target = target; self.exercise = exercise
        }
    }

    @Model final class ChatThread {
        var id = UUID()
        var title = "New chat"
        var created = Date()
        init() {}
    }

    @Model final class ChatMessage {
        var id = UUID()
        var threadID = UUID()
        var date = Date()
        var isUser = true
        var text = ""
        var usage = ""
        init(threadID: UUID, isUser: Bool, text: String, usage: String = "") {
            self.threadID = threadID; self.isUser = isUser; self.text = text; self.usage = usage
        }
    }

    @Model final class SavedReport {
        var id = UUID()
        var date = Date()
        var title = ""
        var summary = ""
        @Attribute(.externalStorage) var pdf = Data()
        init(title: String, summary: String, pdf: Data) { self.title = title; self.summary = summary; self.pdf = pdf }
    }

    /// Cached Apple Health totals for one calendar day. Zero means no data.
    @Model final class HealthDay {
        var date = Date()
        var steps = 0.0
        var distanceKm = 0.0
        var activeKcal = 0.0
        var restingKcal = 0.0
        var exerciseMin = 0.0
        var sleepHours = 0.0
        var heartRate = 0.0
        var restingHR = 0.0
        init(date: Date) { self.date = date }
    }
}

struct SetLog: Codable, Hashable, Identifiable {
    var id = UUID()
    var reps = 10
    var kg = 0.0
    var done = false
}

struct ExerciseLog: Codable, Hashable, Identifiable {
    var id = UUID()
    var name = ""
    var muscle = "Other"
    var notes = ""
    var sets: [SetLog] = [SetLog(), SetLog(), SetLog()]
}

typealias Profile = SchemaV1.Profile
typealias WeightEntry = SchemaV1.WeightEntry
typealias MeasurementEntry = SchemaV1.MeasurementEntry
typealias ProgressPhoto = SchemaV1.ProgressPhoto
typealias Routine = SchemaV1.Routine
typealias Workout = SchemaV1.Workout
typealias FoodEntry = SchemaV1.FoodEntry
typealias WaterEntry = SchemaV1.WaterEntry
typealias Goal = SchemaV1.Goal
typealias ChatThread = SchemaV1.ChatThread
typealias ChatMessage = SchemaV1.ChatMessage
typealias SavedReport = SchemaV1.SavedReport
typealias HealthDay = SchemaV1.HealthDay

enum MigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum Store {
    @MainActor static let shared: Result<ModelContainer, Error> = Result { try make() }

    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = ModelConfiguration("PulseFit", schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: MigrationPlan.self, configurations: [config])
    }
}

extension ModelContext {
    func all<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? fetch(FetchDescriptor<T>())) ?? []
    }
    func profile() -> Profile {
        if let existing = all(Profile.self).first { return existing }
        let created = Profile()
        insert(created)
        return created
    }
}
