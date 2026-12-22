import XCTest
import SwiftData
@testable import PulseFit

@MainActor
final class SimulatorSmokeTests: XCTestCase {
    func testCoreFlowsInMemorySimulatorStore() throws {
        let container = try Store.make(inMemory: true)
        let context = container.mainContext

        let profile = context.profile()
        profile.name = "SimUser"
        profile.heightCm = 175
        profile.goalWeightKg = 70
        profile.stepGoal = 8000
        profile.calorieGoal = 2200
        profile.proteinGoal = 120
        profile.workoutsPerWeek = 3
        profile.onboarded = true

        context.insert(WeightEntry(date: .now, kg: 72.0, note: "Sim"))
        context.insert(FoodEntry(date: .now, meal: "Lunch", name: "Salmon rice bowl", kcal: 650, protein: 42, carbs: 70, fat: 18))
        context.insert(Workout(
            date: .now,
            name: "Sim Push",
            kind: "Strength",
            minutes: 45,
            exercises: [
                ExerciseLog(name: "Bench press", muscle: "Chest", sets: [
                    SetLog(reps: 8, kg: 60, done: true)
                ])
            ]
        ))

        let today = HealthDay(date: Calendar.current.startOfDay(for: .now))
        today.steps = 5200
        today.sleepHours = 7.5
        today.restingHR = 58
        context.insert(today)

        let goal = Goal(title: "Bench press 80 kg", kind: "strength", target: 80, exercise: "Bench press")
        context.insert(goal)
        try context.save()

        // Verify goal progress calculation
        XCTAssertEqual(GoalEngine.progress(goal, context: context), 0.75, accuracy: 0.001)

        // Verify AI coach context builds cleanly without water entries
        let summary = CoachContext.build(context: context, question: "How is my protein and bench press?", shared: Set(ContextSection.allCases))
        XCTAssertTrue(summary.contains("Bench press"))
        XCTAssertTrue(summary.contains("NUTRITION"))
        XCTAssertFalse(summary.contains("WATER"))

        // Verify widget snapshot updates from live context
        WidgetSnapshotWriter.write(context: context)
        let snapshot = WidgetSnapshot.load()
        XCTAssertEqual(snapshot.steps, 5200, accuracy: 0.1)
        XCTAssertEqual(snapshot.protein, 42, accuracy: 0.1)
        XCTAssertEqual(snapshot.weightKg, 72.0, accuracy: 0.1)
    }

    func testGreetingEngineWithoutWater() {
        let line = GreetingEngine.build(name: "Alex", streak: 3, steps: 2000, stepGoal: 8000, sleepHours: 8)
        XCTAssertTrue(line.headline.contains("Alex"))
        XCTAssertFalse(line.subtitle.lowercased().contains("water"))
    }
}
