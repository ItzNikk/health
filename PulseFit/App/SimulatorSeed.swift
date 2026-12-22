import Foundation
import SwiftData

#if DEBUG
@MainActor
enum SimulatorSeed {
    /// Pass `--simulator-seed` as a launch argument in Xcode Scheme → Run → Arguments
    /// to skip onboarding and load realistic sample data inside the iOS Simulator.
    static func seedIfRequested(context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains("--simulator-seed") else { return }
        let profile = context.profile()
        guard !profile.onboarded else { return }

        profile.name = "Alex"
        profile.sex = "Prefer not to say"
        profile.heightCm = 176
        profile.goalWeightKg = 70
        profile.activityLevel = "Moderate"
        profile.focus = "Get stronger"
        profile.equipment = "Full gym"
        profile.stepGoal = 8000
        profile.calorieGoal = 2200
        profile.proteinGoal = 130
        profile.carbGoal = 240
        profile.fatGoal = 70
        profile.workoutsPerWeek = 3
        profile.metric = true
        profile.onboarded = true

        let now = Date.now
        for offset in stride(from: 21, through: 0, by: -3) {
            let date = now.addingTimeInterval(-Double(offset) * Analytics.day)
            let kg = 73.8 - Double(21 - offset) * 0.08
            context.insert(WeightEntry(date: date, kg: (kg * 10).rounded() / 10, note: offset == 0 ? "Morning weigh-in" : ""))
        }

        context.insert(Workout(
            date: now.addingTimeInterval(-1 * Analytics.day),
            name: "Upper Body Push",
            kind: "Strength",
            minutes: 48,
            calories: 310,
            exercises: [
                ExerciseLog(name: "Bench Press (Barbell)", muscle: "Chest", sets: [
                    SetLog(reps: 8, kg: 60, done: true),
                    SetLog(reps: 8, kg: 65, done: true),
                    SetLog(reps: 6, kg: 67.5, done: true)
                ]),
                ExerciseLog(name: "Overhead Press (Barbell)", muscle: "Shoulders", sets: [
                    SetLog(reps: 10, kg: 35, done: true),
                    SetLog(reps: 8, kg: 40, done: true)
                ])
            ]
        ))

        context.insert(Workout(
            date: now.addingTimeInterval(-3 * Analytics.day),
            name: "Leg Day",
            kind: "Strength",
            minutes: 55,
            calories: 380,
            exercises: [
                ExerciseLog(name: "Squat (Barbell)", muscle: "Legs", sets: [
                    SetLog(reps: 8, kg: 80, done: true),
                    SetLog(reps: 6, kg: 90, done: true)
                ])
            ]
        ))

        context.insert(FoodEntry(date: now, meal: "Breakfast", name: "Greek yogurt & berries", kcal: 360, protein: 28, carbs: 38, fat: 9))
        context.insert(FoodEntry(date: now, meal: "Lunch", name: "Grilled chicken bowl", kcal: 620, protein: 48, carbs: 64, fat: 18))

        let day = HealthDay(date: Calendar.current.startOfDay(for: now))
        day.steps = 6420
        day.distanceKm = 4.8
        day.activeKcal = 410
        day.restingKcal = 1580
        day.exerciseMin = 38
        day.sleepHours = 7.4
        day.heartRate = 72
        day.restingHR = 59
        context.insert(day)

        context.insert(Goal(title: "3 workouts a week", kind: "frequency", target: 3))
        context.insert(Goal(title: "Bench press 80 kg", kind: "strength", target: 80, exercise: "Bench Press (Barbell)"))
        context.insert(Goal(title: "8000 steps a day", kind: "steps", target: 8000))

        try? context.save()
        WidgetSnapshotWriter.write(context: context)
    }
}
#endif
