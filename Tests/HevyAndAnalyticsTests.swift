import SwiftData
import XCTest
@testable import PulseFit

final class HevyImporterTests: XCTestCase {
    func testRFC4180ParsingHandlesQuotesEscapesCRLFAndBlankLines() {
        let csv = "\u{FEFF}\"title\",\"notes\",\"reps\"\r\n\r\n\"Push, Heavy\",\"Felt \"\"great\"\" today\nstrong\",8\r\n\"Pull\",simple,10\r\n"
        let rows = HevyImporter.parseCSV(csv)

        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0], ["title", "notes", "reps"])
        XCTAssertEqual(rows[1], ["Push, Heavy", "Felt \"great\" today\nstrong", "8"])
        XCTAssertEqual(rows[2], ["Pull", "simple", "10"])
    }

    func testSetTypeMapping() {
        XCTAssertEqual(HevyImporter.mapSetType("warmup"), .warmup)
        XCTAssertEqual(HevyImporter.mapSetType("Warm Up"), .warmup)
        XCTAssertEqual(HevyImporter.mapSetType("dropset"), .drop)
        XCTAssertEqual(HevyImporter.mapSetType("drop"), .drop)
        XCTAssertEqual(HevyImporter.mapSetType("FAILURE"), .failure)
        XCTAssertEqual(HevyImporter.mapSetType("normal"), .working)
        XCTAssertEqual(HevyImporter.mapSetType(""), .working)
        XCTAssertEqual(HevyImporter.mapSetType("custom"), .working)
    }

    func testWeightLbsConversion() throws {
        let quotedCSV = """
        title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_lbs,reps,distance_km,duration_seconds,rpe
        Upper A,"12 Jan 2026, 09:00","12 Jan 2026, 10:00",,Bench press,,,0,normal,220.462262,5,,,8
        """
        let preview = try HevyImporter.preview(csv: quotedCSV, existingIDs: [])
        XCTAssertEqual(preview.importedCount, 1)
        let kg = try XCTUnwrap(preview.workouts.first?.exercises.first?.sets.first?.kg)
        XCTAssertEqual(kg, 100.0, accuracy: 0.01)
    }

    func testSupersetGroupingAndDuplicateSkipping() throws {
        let csv = """
        title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe
        Push Day,"2026-01-15T10:00:00Z","2026-01-15T10:50:00Z","Good session","Bench press",1,"Pause reps",0,warmup,40,10,,,6
        Push Day,"2026-01-15T10:00:00Z","2026-01-15T10:50:00Z","Good session","Bench press",1,,1,normal,80,8,,,8.5
        Push Day,"2026-01-15T10:00:00Z","2026-01-15T10:50:00Z","Good session","Push-up",1,,0,failure,0,20,,,10
        Leg Day,"2026-01-16T08:00:00Z","2026-01-16T08:45:00Z",,"Back squat",,,0,dropset,100,6,,,9
        """

        let firstPreview = try HevyImporter.preview(csv: csv, existingIDs: [])
        XCTAssertEqual(firstPreview.importedCount, 2)
        XCTAssertEqual(firstPreview.skippedCount, 0)
        XCTAssertEqual(firstPreview.exerciseCount, 3)
        XCTAssertEqual(firstPreview.setCount, 4)

        let push = try XCTUnwrap(firstPreview.workouts.first)
        XCTAssertEqual(push.externalID, "hevy:2026-01-15T10:00:00Z|Push Day")
        XCTAssertEqual(push.minutes, 50, accuracy: 0.01)
        XCTAssertEqual(push.exercises.count, 2)
        XCTAssertEqual(push.exercises[0].supersetGroup, 1)
        XCTAssertEqual(push.exercises[1].supersetGroup, 1)
        XCTAssertEqual(push.exercises[0].sets.map(\.type), [.warmup, .working])
        XCTAssertEqual(push.exercises[1].sets.first?.type, .failure)

        let secondPreview = try HevyImporter.preview(csv: csv, existingIDs: ["hevy:2026-01-15T10:00:00Z|Push Day"])
        XCTAssertEqual(secondPreview.importedCount, 1)
        XCTAssertEqual(secondPreview.skippedCount, 1)
        XCTAssertEqual(secondPreview.workouts.first?.name, "Leg Day")
        XCTAssertEqual(secondPreview.workouts.first?.exercises.first?.sets.first?.type, .drop)
    }

    @MainActor
    func testImportIntoStoreSetsSourceAndSkipsDuplicates() throws {
        let csv = """
        title,start_time,end_time,description,exercise_title,superset_id,exercise_notes,set_index,set_type,weight_kg,reps,distance_km,duration_seconds,rpe
        Full Body,"2026-02-01T12:00:00Z","2026-02-01T13:00:00Z","Note","Deadlift",,,0,normal,120,5,,,8
        """
        let container = try Store.make(inMemory: true)
        let preview = try HevyImporter.preview(csv: csv, existingIDs: [])

        let firstInsert = try HevyImporter.importInto(container.mainContext, preview: preview)
        let secondInsert = try HevyImporter.importInto(container.mainContext, preview: preview)

        XCTAssertEqual(firstInsert, 1)
        XCTAssertEqual(secondInsert, 0)

        let saved = try XCTUnwrap(container.mainContext.all(Workout.self).first)
        XCTAssertEqual(saved.source, "hevy")
        XCTAssertEqual(saved.externalID, "hevy:2026-02-01T12:00:00Z|Full Body")
        XCTAssertEqual(saved.exercises.first?.sets.first?.kg, 120)
    }
}

final class ExtendedAnalyticsTests: XCTestCase {
    func testWorkingSetsAndVolumeExcludeWarmup() {
        let sets = [
            SetLog(reps: 10, kg: 60, done: true, type: .warmup),
            SetLog(reps: 8, kg: 100, done: true, type: .working),
            SetLog(reps: 6, kg: 80, done: true, type: .drop),
            SetLog(reps: 5, kg: 100, done: true, type: .failure),
            SetLog(reps: 10, kg: 100, done: false, type: .working)
        ]

        let working = Analytics.workingSets(sets)
        XCTAssertEqual(working.count, 3)
        XCTAssertFalse(working.contains { $0.type == .warmup })

        let exercise = ExerciseLog(name: "Bench press", muscle: "Chest", sets: sets)
        // 8*100 + 6*80 + 5*100 = 800 + 480 + 500 = 1780 (warmup & undone excluded)
        XCTAssertEqual(Analytics.volume([exercise]), 1780, accuracy: 0.01)
    }

    func testWeeklyMuscleSetsCountsLastSevenDaysOnly() {
        let now = Date.now
        let recent = Workout(
            date: now.addingTimeInterval(-2 * Analytics.day),
            name: "Push",
            kind: "Strength",
            minutes: 45,
            exercises: [
                ExerciseLog(name: "Bench press", muscle: "Chest", sets: [
                    SetLog(reps: 10, kg: 40, done: true, type: .warmup),
                    SetLog(reps: 8, kg: 80, done: true, type: .working),
                    SetLog(reps: 8, kg: 80, done: true, type: .working)
                ])
            ]
        )
        let old = Workout(
            date: now.addingTimeInterval(-10 * Analytics.day),
            name: "Old Push",
            kind: "Strength",
            minutes: 45,
            exercises: [
                ExerciseLog(name: "Bench press", muscle: "Chest", sets: [
                    SetLog(reps: 8, kg: 80, done: true, type: .working)
                ])
            ]
        )

        let muscleSets = Analytics.weeklyMuscleSets([recent, old], now: now)
        let chest = muscleSets.first { $0.muscle == "Chest" }
        XCTAssertEqual(chest?.sets, 2)
    }

    func testPersonalRecordsAndReadinessScore() throws {
        let w1 = Workout(
            date: .now,
            name: "Session 1",
            kind: "Strength",
            minutes: 45,
            exercises: [
                ExerciseLog(name: "Back squat", muscle: "Legs", sets: [
                    SetLog(reps: 5, kg: 100, done: true, type: .working),
                    SetLog(reps: 10, kg: 60, done: true, type: .warmup)
                ])
            ]
        )
        let prs = Analytics.personalRecords([w1])
        let squat = try XCTUnwrap(prs["Back squat"])
        XCTAssertEqual(squat.bestWeight, 100, accuracy: 0.01)
        XCTAssertEqual(squat.best1RM, Analytics.oneRepMax(kg: 100, reps: 5), accuracy: 0.01)

        // Empty / zero data must return nil (never fake scores)
        XCTAssertNil(Analytics.readinessScore(sleepHours: 0, restingHR: 0, baselineRHR: 0, hrvMs: 0))

        let validScore = try XCTUnwrap(
            Analytics.readinessScore(sleepHours: 8, restingHR: 54, baselineRHR: 56, hrvMs: 68)
        )
        XCTAssertTrue((0...100).contains(validScore))
    }

    func testConsistencyGridShapeAndCounts() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 12))!
        let dates = [
            now,
            now.addingTimeInterval(-3600),
            calendar.date(byAdding: .day, value: -1, to: now)!
        ]

        let grid = Analytics.consistencyGrid(dates: dates, weeks: 12, now: now, calendar: calendar)
        XCTAssertEqual(grid.count, 12)
        XCTAssertTrue(grid.allSatisfy { $0.count == 7 })
        let total = grid.flatMap { $0 }.reduce(0, +)
        XCTAssertEqual(total, 3)
    }
}
