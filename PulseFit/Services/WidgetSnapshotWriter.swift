import Foundation
import SwiftData
import WidgetKit

@MainActor
enum WidgetSnapshotWriter {
    static func write(context: ModelContext) {
        let profile = context.all(Profile.self).first
        let todayHealth = context.all(HealthDay.self).first { Calendar.current.isDateInToday($0.date) }
        let workouts = context.all(Workout.self)
        let latestWeight = context.all(WeightEntry.self).max { $0.date < $1.date }
        let weekStart = Date.now.addingTimeInterval(-7 * Analytics.day)

        let liveSteps = Double(StepsService.shared.steps ?? 0)
        let steps = max(todayHealth?.steps ?? 0, liveSteps)

        let snapshot = WidgetSnapshot(
            updatedAt: .now,
            steps: steps,
            stepGoal: profile?.stepGoal ?? 8000,
            calories: todayHealth?.activeKcal ?? 0,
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
