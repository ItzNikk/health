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
