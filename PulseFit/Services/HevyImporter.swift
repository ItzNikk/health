import Foundation
import SwiftData

// MARK: - Errors

enum HevyImportError: LocalizedError, Equatable {
    case emptyFile
    case missingRequiredColumns([String])
    case noValidRows

    var errorDescription: String? {
        switch self {
        case .emptyFile:
            "The CSV file is empty."
        case .missingRequiredColumns(let cols):
            "Missing required Hevy CSV columns: \(cols.joined(separator: ", "))."
        case .noValidRows:
            "No workout rows were found in this CSV file."
        }
    }
}

// MARK: - Preview Models

struct HevyParsedWorkout: Identifiable, Sendable, Equatable {
    let externalID: String
    let date: Date
    let name: String
    let minutes: Double
    let distanceKm: Double
    let notes: String
    let exercises: [ExerciseLog]

    var id: String { externalID }

    var setCount: Int {
        exercises.reduce(0) { $0 + $1.sets.count }
    }
}

struct HevyImportPreview: Sendable {
    let workouts: [HevyParsedWorkout]
    let skippedCount: Int
    let warnings: [String]

    var importedCount: Int { workouts.count }
    var exerciseCount: Int { workouts.reduce(0) { $0 + $1.exercises.count } }
    var setCount: Int { workouts.reduce(0) { $0 + $1.setCount } }

    var dateRange: ClosedRange<Date>? {
        guard let minDate = workouts.map(\.date).min(),
              let maxDate = workouts.map(\.date).max() else { return nil }
        return minDate...maxDate
    }

    // Convenience aliases matching importer summary terminology
    var imported: Int { importedCount }
    var skipped: Int { skippedCount }
    var exercises: Int { exerciseCount }
}

// MARK: - Importer

enum HevyImporter {
    static let sourceName = "hevy"
    private static let lbsToKgFactor = 0.45359237

    private static let dateFormats: [String] = [
        "d MMM yyyy, HH:mm",
        "d MMM yyyy, HH:mm:ss",
        "dd MMM yyyy, HH:mm",
        "dd MMM yyyy, HH:mm:ss",
        "MMM d, yyyy, HH:mm",
        "MMM d, yyyy, h:mm a",
        "d MMM yyyy, h:mm a",
        "yyyy-MM-dd HH:mm:ss",
        "yyyy-MM-dd HH:mm",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd'T'HH:mm",
        "yyyy-MM-dd"
    ]

    // MARK: Public API

    /// Parses a Hevy CSV export and compares deterministic `externalID`s against `existingIDs`.
    static func preview(csv: String, existingIDs: Set<String>) throws -> HevyImportPreview {
        let rows = parseCSV(csv)
        guard let headerRow = rows.first else {
            throw HevyImportError.emptyFile
        }

        let headers = buildHeaderIndex(headerRow)
        let required = ["title", "start_time", "exercise_title"]
        let missing = required.filter { headers[$0] == nil }
        if !missing.isEmpty {
            throw HevyImportError.missingRequiredColumns(missing)
        }

        let dataRows = rows.dropFirst().filter { row in
            row.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        guard !dataRows.isEmpty else {
            throw HevyImportError.noValidRows
        }

        struct RawRow {
            let order: Int
            let title: String
            let startTimeRaw: String
            let endTimeRaw: String
            let description: String
            let exerciseTitle: String
            let supersetRaw: String
            let exerciseNotes: String
            let setIndex: Int?
            let setType: SetType
            let weightKg: Double
            let reps: Int
            let distanceKm: Double
            let durationSeconds: Double
            let rpe: Double?
        }

        var parsedRows: [RawRow] = []
        var warnings: [String] = []
        parsedRows.reserveCapacity(dataRows.count)

        for (offset, row) in dataRows.enumerated() {
            let title = value(in: row, headers: headers, key: "title")
            let startRaw = value(in: row, headers: headers, key: "start_time")
            let exerciseTitle = value(in: row, headers: headers, key: "exercise_title")

            guard !title.isEmpty || !startRaw.isEmpty else {
                continue
            }
            guard !exerciseTitle.isEmpty else {
                warnings.append("Row \(offset + 2) skipped: missing exercise_title.")
                continue
            }

            let weightKg: Double
            let weightKgRaw = value(in: row, headers: headers, key: "weight_kg")
            let weightLbsRaw = value(in: row, headers: headers, key: "weight_lbs")
            if let kg = parseDouble(weightKgRaw) {
                weightKg = max(kg, 0)
            } else if let lbs = parseDouble(weightLbsRaw) {
                weightKg = max(lbsToKg(lbs), 0)
            } else {
                weightKg = 0
            }

            let repsVal = parseInt(value(in: row, headers: headers, key: "reps")) ?? 0
            let distVal = parseDouble(value(in: row, headers: headers, key: "distance_km"))
                ?? parseDouble(value(in: row, headers: headers, key: "distance_miles")).map { $0 * 1.609344 } ?? 0
            let durVal = parseDouble(value(in: row, headers: headers, key: "duration_seconds")) ?? 0
            let rpeVal = parseDouble(value(in: row, headers: headers, key: "rpe"))
            let setIdx = parseInt(value(in: row, headers: headers, key: "set_index"))

            parsedRows.append(RawRow(
                order: offset,
                title: title.isEmpty ? "Hevy Workout" : title,
                startTimeRaw: startRaw,
                endTimeRaw: value(in: row, headers: headers, key: "end_time"),
                description: value(in: row, headers: headers, key: "description"),
                exerciseTitle: exerciseTitle,
                supersetRaw: value(in: row, headers: headers, key: "superset_id"),
                exerciseNotes: value(in: row, headers: headers, key: "exercise_notes"),
                setIndex: setIdx,
                setType: mapSetType(value(in: row, headers: headers, key: "set_type")),
                weightKg: weightKg,
                reps: max(repsVal, 0),
                distanceKm: max(distVal, 0),
                durationSeconds: max(durVal, 0),
                rpe: rpeVal
            ))
        }

        guard !parsedRows.isEmpty else {
            throw HevyImportError.noValidRows
        }

        // Group rows into workouts by (title, start_time) preserving first-seen order.
        struct WorkoutKey: Hashable {
            let title: String
            let startTimeRaw: String
        }

        var workoutOrder: [WorkoutKey] = []
        var groupedWorkouts: [WorkoutKey: [RawRow]] = [:]
        for raw in parsedRows {
            let key = WorkoutKey(title: raw.title, startTimeRaw: raw.startTimeRaw)
            if groupedWorkouts[key] == nil {
                workoutOrder.append(key)
            }
            groupedWorkouts[key, default: []].append(raw)
        }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]
        var workoutsToImport: [HevyParsedWorkout] = []
        var seenExternalIDs = existingIDs
        var skippedCount = 0

        for key in workoutOrder {
            guard let wRows = groupedWorkouts[key], let first = wRows.first else { continue }

            let startDate = parseDate(first.startTimeRaw)
            if startDate == nil && !first.startTimeRaw.isEmpty {
                warnings.append("Could not parse start_time \"\(first.startTimeRaw)\" for \"\(key.title)\".")
            }
            let effectiveDate = startDate ?? .now
            let isoStart = startDate.map { isoFormatter.string(from: $0) } ?? first.startTimeRaw
            let externalID = "hevy:\(isoStart)|\(key.title)"

            if seenExternalIDs.contains(externalID) {
                skippedCount += 1
                continue
            }
            seenExternalIDs.insert(externalID)

            // Workout duration: prefer end_time - start_time, else sum of duration_seconds.
            let endDate = wRows.lazy.compactMap { parseDate($0.endTimeRaw) }.first
            let minutes: Double
            if let start = startDate, let end = endDate, end > start {
                minutes = (end.timeIntervalSince(start) / 60).rounded()
            } else {
                let totalSeconds = wRows.reduce(0.0) { $0 + $1.durationSeconds }
                minutes = totalSeconds > 0 ? (totalSeconds / 60).rounded() : 0
            }

            let distanceKm = wRows.reduce(0.0) { $0 + $1.distanceKm }
            let notes = wRows.first { !$0.description.isEmpty }?.description ?? ""

            // Group exercises by (exercise_title, contiguous order block).
            struct ExerciseBlock {
                let name: String
                let supersetGroup: Int?
                var notes: String
                var sets: [(index: Int, order: Int, log: SetLog)]
            }

            var blocks: [ExerciseBlock] = []
            for raw in wRows {
                let supersetGroup = parseSupersetGroup(raw.supersetRaw)
                if let last = blocks.last,
                   last.name == raw.exerciseTitle,
                   last.supersetGroup == supersetGroup {
                    var updated = blocks.removeLast()
                    if updated.notes.isEmpty && !raw.exerciseNotes.isEmpty {
                        updated.notes = raw.exerciseNotes
                    }
                    let log = SetLog(
                        reps: raw.reps,
                        kg: raw.weightKg,
                        done: true,
                        type: raw.setType,
                        rpe: raw.rpe,
                        seconds: raw.durationSeconds > 0 ? Int(raw.durationSeconds) : nil,
                        meters: raw.distanceKm > 0 ? raw.distanceKm * 1000 : nil
                    )
                    updated.sets.append((index: raw.setIndex ?? updated.sets.count, order: raw.order, log: log))
                    blocks.append(updated)
                } else {
                    let log = SetLog(
                        reps: raw.reps,
                        kg: raw.weightKg,
                        done: true,
                        type: raw.setType,
                        rpe: raw.rpe,
                        seconds: raw.durationSeconds > 0 ? Int(raw.durationSeconds) : nil,
                        meters: raw.distanceKm > 0 ? raw.distanceKm * 1000 : nil
                    )
                    blocks.append(ExerciseBlock(
                        name: raw.exerciseTitle,
                        supersetGroup: supersetGroup,
                        notes: raw.exerciseNotes,
                        sets: [(index: raw.setIndex ?? 0, order: raw.order, log: log)]
                    ))
                }
            }

            let exercises: [ExerciseLog] = blocks.map { block in
                let sortedSets = block.sets
                    .sorted { lhs, rhs in
                        lhs.index != rhs.index ? lhs.index < rhs.index : lhs.order < rhs.order
                    }
                    .map(\.log)
                return ExerciseLog(
                    name: block.name,
                    muscle: inferredMuscle(for: block.name),
                    notes: block.notes,
                    sets: sortedSets,
                    supersetGroup: block.supersetGroup,
                    restSeconds: 90
                )
            }

            workoutsToImport.append(HevyParsedWorkout(
                externalID: externalID,
                date: effectiveDate,
                name: key.title,
                minutes: minutes,
                distanceKm: distanceKm,
                notes: notes,
                exercises: exercises
            ))
        }

        return HevyImportPreview(
            workouts: workoutsToImport,
            skippedCount: skippedCount,
            warnings: warnings
        )
    }

    /// Inserts previewed workouts into SwiftData, skipping any `externalID` that already exists.
    /// Returns the number of newly inserted workouts.
    @discardableResult
    static func importInto(_ context: ModelContext, preview: HevyImportPreview) throws -> Int {
        var existingIDs = Set(
            context.all(Workout.self)
                .map(\.externalID)
                .filter { !$0.isEmpty }
        )

        let existing = context.all(Workout.self).map { ($0.name, $0.date) }
        var insertedCount = 0
        for item in preview.workouts {
            guard !existingIDs.contains(item.externalID),
                  !existing.contains(where: { $0.0 == item.name && abs($0.1.timeIntervalSince(item.date)) < 60 }) else { continue }
            let workout = Workout(
                date: item.date,
                name: item.name,
                kind: "Strength",
                minutes: item.minutes,
                distanceKm: item.distanceKm,
                calories: 0,
                notes: item.notes,
                exercises: item.exercises,
                externalID: item.externalID
            )
            workout.source = sourceName
            context.insert(workout)
            existingIDs.insert(item.externalID)
            insertedCount += 1
        }

        if insertedCount > 0 {
            try context.save()
        }
        return insertedCount
    }

    // MARK: Pure Helpers

    /// Pure RFC-4180 CSV parser handling quoted fields, escaped quotes (`""`), CRLF/LF/CR, and blank lines.
    static func parseCSV(_ raw: String) -> [[String]] {
        var input = raw
        if input.hasPrefix("\u{FEFF}") {
            input.removeFirst()
        }

        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false

        var index = input.startIndex
        while index < input.endIndex {
            let char = input[index]
            let nextIndex = input.index(after: index)

            if inQuotes {
                if char == "\"" {
                    if nextIndex < input.endIndex && input[nextIndex] == "\"" {
                        field.append("\"")
                        index = input.index(after: nextIndex)
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(char)
                }
            } else {
                switch char {
                case "\"":
                    if field.isEmpty {
                        inQuotes = true
                    } else {
                        field.append(char)
                    }
                case ",":
                    row.append(field)
                    field = ""
                case "\r":
                    row.append(field)
                    field = ""
                    if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        rows.append(row)
                    }
                    row = []
                    if nextIndex < input.endIndex && input[nextIndex] == "\n" {
                        index = input.index(after: nextIndex)
                        continue
                    }
                case "\n":
                    row.append(field)
                    field = ""
                    if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        rows.append(row)
                    }
                    row = []
                default:
                    field.append(char)
                }
            }

            index = nextIndex
        }

        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                rows.append(row)
            }
        }

        return rows
    }

    static func mapSetType(_ raw: String) -> SetType {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "warmup", "warm_up", "warm up":
            .warmup
        case "dropset", "drop", "drop_set", "drop set":
            .drop
        case "failure":
            .failure
        default:
            .working
        }
    }

    static func lbsToKg(_ lbs: Double) -> Double {
        lbs * lbsToKgFactor
    }

    static func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let isoFractionalFormatter = ISO8601DateFormatter()
        isoFractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]
        if let date = isoFractionalFormatter.date(from: trimmed) ?? isoFormatter.date(from: trimmed) {
            return date
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)

        for format in dateFormats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    static func inferredMuscle(for exerciseName: String) -> String {
        let needle = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = Catalog.exercises.first(where: { $0.name.lowercased() == needle }) {
            return exact.muscle
        }
        if let partial = Catalog.exercises.first(where: {
            needle.contains($0.name.lowercased()) || $0.name.lowercased().contains(needle)
        }) {
            return partial.muscle
        }
        return "Other"
    }

    // MARK: Private Helpers

    private static func buildHeaderIndex(_ headerRow: [String]) -> [String: Int] {
        var map: [String: Int] = [:]
        for (idx, raw) in headerRow.enumerated() {
            let normalized = raw
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .replacingOccurrences(of: " ", with: "_")
            if !normalized.isEmpty {
                map[normalized] = idx
            }
        }
        return map
    }

    private static func value(in row: [String], headers: [String: Int], key: String) -> String {
        guard let idx = headers[key], idx < row.count else { return "" }
        return row[idx].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseDouble(_ raw: String) -> Double? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    private static func parseInt(_ raw: String) -> Int? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        if let direct = Int(cleaned) { return direct }
        if let doubleVal = Double(cleaned), doubleVal.isFinite { return Int(doubleVal.rounded()) }
        return nil
    }

    private static func parseSupersetGroup(_ raw: String) -> Int? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        if let id = Int(cleaned) {
            return id
        }
        // Deterministic positive index if Hevy emits non-numeric superset identifiers
        let scalarSum = cleaned.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return scalarSum > 0 ? (scalarSum % 99) + 1 : nil
    }
}
