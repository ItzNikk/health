import XCTest
import SwiftData
@testable import PulseFit

final class AnalyticsTests: XCTestCase {
    private func series(_ values: [Double], step: Double = 1) -> [Point] {
        values.enumerated().map { Point(date: Date.now.addingTimeInterval(-Double(values.count - 1 - $0.offset) * step * Analytics.day), value: $0.element) }
    }

    func testSteadyLossIsNotAPlateau() throws {
        let trend = try XCTUnwrap(Analytics.weightTrend(series((0..<28).map { 80 - Double($0) * 0.1 })))
        XCTAssertEqual(try XCTUnwrap(trend.weeklyRate), -0.7, accuracy: 0.05)
        XCTAssertFalse(trend.plateau)
    }

    func testFlatWeightIsAPlateau() throws {
        XCTAssertTrue(try XCTUnwrap(Analytics.weightTrend(series(Array(repeating: 70, count: 28)))).plateau)
    }

    func testShortHistoryHasNoRate() {
        XCTAssertNil(Analytics.weeklySlope(series([70, 71, 69])))
    }

    func testStreakAndGoal() {
        let now = Date.now
        XCTAssertEqual(Analytics.streak([now, now.addingTimeInterval(-Analytics.day)]), 2)
        XCTAssertEqual(Analytics.goalProgress(start: 90, current: 85, goal: 80), 0.5, accuracy: 0.001)
    }

    func testSleepOverlapCountsOnce() {
        let start = Date.now
        let a = DateInterval(start: start, duration: 7200)
        let b = DateInterval(start: start.addingTimeInterval(3600), duration: 7200)
        XCTAssertEqual(HealthService.unionHours([a, b]), 3, accuracy: 0.001)
    }
}

final class CoachTests: XCTestCase {
    private var settings: CoachSettings {
        CoachSettings(provider: .openAI, endpoint: "https://example.com/v1/chat/completions", model: "m", instructions: "", consent: true, shared: [])
    }

    func testRejectsPlainHTTP() {
        var bad = settings
        bad.endpoint = "http://example.com"
        XCTAssertThrowsError(try CoachService.request(settings: bad, system: "s", messages: [], key: "k"))
    }

    func testServerErrorThrows() {
        XCTAssertThrowsError(try CoachService.parse(Data("nope".utf8), status: 500))
        XCTAssertThrowsError(try CoachService.parse(Data("{}".utf8), status: 200))
    }

    func testParsesBothFormats() throws {
        let openAI = #"{"choices":[{"message":{"content":"hi"}}]}"#
        let anthropic = #"{"content":[{"type":"text","text":"hello"}]}"#
        XCTAssertEqual(try CoachService.parse(Data(openAI.utf8), status: 200).text, "hi")
        XCTAssertEqual(try CoachService.parse(Data(anthropic.utf8), status: 200).text, "hello")
    }
}

@MainActor
final class DataTests: XCTestCase {
    func testBackupRoundTripAndNoDuplicates() throws {
        let source = try Store.make(inMemory: true)
        source.mainContext.insert(WeightEntry(kg: 72.5, note: "n"))
        source.mainContext.insert(Workout(name: "Push", kind: "Strength", minutes: 40, exercises: [ExerciseLog(name: "Bench press")]))
        try source.mainContext.save()
        let data = try JSONEncoder().encode(Backup.make(source.mainContext))

        let target = try Store.make(inMemory: true)
        XCTAssertEqual(try Backup.apply(Backup.decode(data), into: target.mainContext), 2)
        XCTAssertEqual(try Backup.apply(Backup.decode(data), into: target.mainContext), 0)
        XCTAssertEqual(target.mainContext.all(WeightEntry.self).first?.kg, 72.5)
        XCTAssertEqual(target.mainContext.all(Workout.self).first?.exercises.first?.name, "Bench press")
    }

    func testInvalidBackupIsRejected() {
        XCTAssertThrowsError(try Backup.decode(Data("{}".utf8)))
    }
}

final class DesignAndHealthTests: XCTestCase {
    func testTimeMoodCoversAllHours() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let dateForHour = { (hour: Int) in
            calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: hour))!
        }
        XCTAssertEqual(TimeMood.current(for: dateForHour(6), calendar: calendar), .dawn)
        XCTAssertEqual(TimeMood.current(for: dateForHour(9), calendar: calendar), .morning)
        XCTAssertEqual(TimeMood.current(for: dateForHour(13), calendar: calendar), .midday)
        XCTAssertEqual(TimeMood.current(for: dateForHour(17), calendar: calendar), .golden)
        XCTAssertEqual(TimeMood.current(for: dateForHour(20), calendar: calendar), .evening)
        XCTAssertEqual(TimeMood.current(for: dateForHour(23), calendar: calendar), .night)
    }

    func testGreetingEngineCyclesAndContextualizes() {
        let first = GreetingEngine.build(name: "Nikk", streak: 5, cycleOffset: 0)
        let second = GreetingEngine.build(name: "Nikk", streak: 5, cycleOffset: 1)
        XCTAssertNotEqual(first.tag, second.tag)
        XCTAssertTrue(first.subtitle.contains("5-day streak"))

        let stepsHit = GreetingEngine.build(name: "Nikk", steps: 10000, stepGoal: 8000)
        XCTAssertTrue(stepsHit.subtitle.contains("step goal"))

        let fallback = GreetingEngine.build(name: "  ")
        XCTAssertTrue(fallback.headline.contains("Friend"))
    }

    func testHealthReadWriteSetsAndWorkoutKind() {
        XCTAssertTrue(HealthCategory.readTypes.count >= HealthCategory.allCases.count)
        XCTAssertTrue(HealthCategory.writeTypes.count >= HealthCategory.writableCases.count)
        XCTAssertEqual(HealthService.workoutKind(for: .running), "Running")
        XCTAssertEqual(HealthService.workoutKind(for: .cycling), "Cycling")
        XCTAssertEqual(HealthService.workoutKind(for: .traditionalStrengthTraining), "Strength")
        XCTAssertEqual(HealthService.workoutKind(for: .yoga), "Cardio")
    }

    func testHealthExtrasCacheRoundTrip() throws {
        var cache = HealthExtrasCache()
        let key = HealthExtrasCache.dayKey(.now)
        cache.days[key] = HealthExtraDay(flights: 8, standMinutes: 45, hrvMs: 62, waterMl: 1750, dietaryKcal: 1950, proteinG: 130, carbsG: 200, fatG: 65)
        cache.importedWaterUUIDs.insert("abc-123")
        cache.events.append(HealthActivityEvent(direction: .write, message: "Saved +250 ml water"))
        let encoded = try JSONEncoder().encode(cache)
        let decoded = try JSONDecoder().decode(HealthExtrasCache.self, from: encoded)
        XCTAssertEqual(decoded.days[key]?.waterMl, 1750)
        XCTAssertEqual(decoded.days[key]?.hrvMs, 62)
        XCTAssertTrue(decoded.importedWaterUUIDs.contains("abc-123"))
        XCTAssertEqual(decoded.events.first?.direction, .write)
    }

    func testUpdateCheckerVersionAndParse() throws {
        XCTAssertTrue(UpdateChecker.isVersion("1.0.12", newerThan: "1.0.3"))
        XCTAssertFalse(UpdateChecker.isVersion("1.0.3", newerThan: "1.0.3"))
        XCTAssertFalse(UpdateChecker.isVersion("1.0.2", newerThan: "1.0.3"))

        let json = """
        {
          "tag_name": "v1.0.15",
          "html_url": "https://github.com/example/health/releases/tag/v1.0.15",
          "body": "Widget update",
          "assets": [
            { "name": "PulseFit.ipa", "browser_download_url": "https://github.com/example/health/releases/download/v1.0.15/PulseFit.ipa" }
          ]
        }
        """
        let info = try UpdateChecker.parseRelease(Data(json.utf8))
        XCTAssertEqual(info.version, "1.0.15")
        XCTAssertEqual(info.ipaURL?.lastPathComponent, "PulseFit.ipa")
        XCTAssertNotNil(info.sideStoreURL)
    }

    func testWidgetSnapshotProgressAndRoundTrip() throws {
        let snap = WidgetSnapshot(
            steps: 4000, stepGoal: 8000,
            calories: 1100, calorieGoal: 2200,
            protein: 60, proteinGoal: 120,
            weightKg: 70, goalWeightKg: 68,
            metric: true, streakDays: 4, weekWorkouts: 2, weeklyTarget: 4
        )
        let data = try JSONEncoder().encode(snap)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: data)
        XCTAssertEqual(decoded.stepProgress, 0.5, accuracy: 0.001)
        XCTAssertEqual(decoded.proteinProgress, 0.5, accuracy: 0.001)
        XCTAssertEqual(decoded.workoutProgress, 0.5, accuracy: 0.001)
        XCTAssertEqual(decoded.formattedWeight, "70.0 kg")
    }
}
