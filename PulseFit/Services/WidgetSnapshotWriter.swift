import Foundation
import SwiftData
import WidgetKit

@MainActor
enum WidgetSnapshotWriter {
    static func write(context: ModelContext) {
        let profile = context.all(Profile.self).first
        let todayHealth = context.all(HealthDay.self).first { Calendar.current.isDateInToday($0.date) }
        let todayFood = context.all(FoodEntry.self).filter { Calendar.current.isDateInToday($0.date) }
        let workouts = context.all(Workout.self)
        let latestWeight = context.all(WeightEntry.self).max { $0.date < $1.date }
        let weekStart = Date.now.addingTimeInterval(-7 * Analytics.day)

        let snapshot = WidgetSnapshot(
            updatedAt: .now,
            steps: todayHealth?.steps ?? 0,
            stepGoal: profile?.stepGoal ?? 8000,
            calories: todayFood.reduce(0) { $0 + $1.kcal },
            calorieGoal: profile?.calorieGoal ?? 2200,
            protein: todayFood.reduce(0) { $0 + $1.protein },
            proteinGoal: profile?.proteinGoal ?? 120,
            weightKg: latestWeight?.kg ?? 0,
            goalWeightKg: profile?.goalWeightKg ?? 0,
            metric: profile?.metric ?? true,
            streakDays: Analytics.streak(workouts.map(\.date)),
            weekWorkouts: workouts.filter { $0.date > weekStart }.count,
            weeklyTarget: max(profile?.workoutsPerWeek ?? 3, 1),
            sleepHours: todayHealth?.sleepHours ?? 0,
            restingHR: todayHealth?.restingHR ?? 0
        )
        snapshot.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
