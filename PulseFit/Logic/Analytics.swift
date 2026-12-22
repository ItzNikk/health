import Foundation

/// Pure calculations, no storage, so they are unit tested.
struct Point: Identifiable, Equatable {
    var date: Date
    var value: Double
    var id: Date { date }
}

struct WeightTrend: Equatable {
    var current: Double
    var previous: Double?
    var average7: Double
    var weeklyRate: Double?
    var plateau: Bool
    var lastIsFluctuation: Bool
}

enum Analytics {
    static let day: TimeInterval = 86_400

    static func dailyAverages(_ points: [Point], calendar: Calendar = .current) -> [Point] {
        let groups = Dictionary(grouping: points) { calendar.startOfDay(for: $0.date) }
        return groups.map { Point(date: $0.key, value: average($0.value.map(\.value))) }.sorted { $0.date < $1.date }
    }

    static func bucket(_ points: [Point], by component: Calendar.Component, sum: Bool = false, calendar: Calendar = .current) -> [Point] {
        let groups = Dictionary(grouping: points) { calendar.dateInterval(of: component, for: $0.date)?.start ?? $0.date }
        return groups.map { key, items in
            let values = items.map(\.value)
            return Point(date: key, value: sum ? values.reduce(0, +) : average(values))
        }.sorted { $0.date < $1.date }
    }

    static func average(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }

    /// Mean of all readings in the trailing window (by date, not by count).
    static func movingAverage(_ points: [Point], days: Double = 7) -> [Point] {
        points.map { point in
            let window = points.filter { $0.date <= point.date && point.date.timeIntervalSince($0.date) < days * day }
            return Point(date: point.date, value: average(window.map(\.value)))
        }
    }

    /// Least-squares slope in units per week.
    static func weeklySlope(_ points: [Point]) -> Double? {
        guard points.count >= 3, let first = points.first, let last = points.last,
              last.date.timeIntervalSince(first.date) >= 7 * day else { return nil }
        let xs = points.map { $0.date.timeIntervalSince(first.date) / day }
        let mx = average(xs), my = average(points.map(\.value))
        let top = zip(xs, points).reduce(0) { $0 + ($1.0 - mx) * ($1.1.value - my) }
        let bottom = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        return bottom > 0 ? top / bottom * 7 : nil
    }

    static func weightTrend(_ raw: [Point], now: Date = .now) -> WeightTrend? {
        let points = dailyAverages(raw.sorted { $0.date < $1.date })
        guard let last = points.last else { return nil }
        let recent = points.filter { now.timeIntervalSince($0.date) <= 28 * day }
        let slope = weeklySlope(recent)
        let span = (recent.last?.date ?? now).timeIntervalSince(recent.first?.date ?? now)
        let plateau = recent.count >= 6 && span >= 20 * day && abs(slope ?? 1) < 0.1
        let week = points.filter { last.date.timeIntervalSince($0.date) < 7 * day }
        let avg = average(week.map(\.value))
        return WeightTrend(current: last.value, previous: points.dropLast().last?.value, average7: avg,
                           weeklyRate: slope, plateau: plateau,
                           lastIsFluctuation: week.count >= 3 && abs(last.value - avg) > 0.5)
    }

    static func goalProgress(start: Double, current: Double, goal: Double) -> Double {
        guard goal > 0, abs(start - goal) > 0.01 else { return 0 }
        return min(max((start - current) / (start - goal), 0), 1)
    }

    /// Consecutive days with activity, ending today or yesterday.
    static func streak(_ dates: [Date], now: Date = .now, calendar: Calendar = .current) -> Int {
        let days = Set(dates.map { calendar.startOfDay(for: $0) })
        var cursor = calendar.startOfDay(for: now)
        if !days.contains(cursor) { cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    /// Share of the weekly target met over the last four weeks, 0 to 100.
    static func consistency(_ dates: [Date], perWeek: Int, now: Date = .now) -> Int {
        guard perWeek > 0 else { return 0 }
        let weeks = (0..<4).map { index -> Double in
            let end = now.addingTimeInterval(-Double(index) * 7 * day)
            let start = end.addingTimeInterval(-7 * day)
            let count = dates.filter { $0 > start && $0 <= end }.count
            return min(Double(count) / Double(perWeek), 1)
        }
        return Int((average(weeks) * 100).rounded())
    }

    /// Epley estimate.
    static func oneRepMax(kg: Double, reps: Int) -> Double {
        reps <= 0 ? 0 : reps == 1 ? kg : kg * (1 + Double(reps) / 30)
    }

    /// Completed sets excluding warm-ups.
    static func workingSets(_ sets: [SetLog]) -> [SetLog] {
        sets.filter { $0.done && $0.type != .warmup }
    }

    /// Total load (kg * reps) across completed working sets, excluding warm-ups.
    static func volume(_ exercises: [ExerciseLog]) -> Double {
        exercises.filter { ExerciseType.of($0.name) != .assisted }.flatMap { workingSets($0.sets) }.reduce(0) { $0 + $1.kg * Double($1.reps) }
    }

    /// Number of completed working sets per muscle group over the last 7 days.
    static func weeklyMuscleSets(_ workouts: [Workout], now: Date = .now) -> [(muscle: String, sets: Int)] {
        let cutoff = now.addingTimeInterval(-7 * day)
        var counts: [String: Int] = [:]
        for workout in workouts where workout.date >= cutoff && workout.date <= now {
            for exercise in workout.exercises {
                let done = workingSets(exercise.sets).count
                guard done > 0 else { continue }
                counts[exercise.muscle, default: 0] += done
            }
        }
        return counts
            .map { (muscle: $0.key, sets: $0.value) }
            .sorted { $0.sets == $1.sets ? $0.muscle < $1.muscle : $0.sets > $1.sets }
    }

    /// Best recorded weight and estimated 1RM per exercise across working sets.
    static func personalRecords(_ workouts: [Workout]) -> [String: (bestWeight: Double, best1RM: Double)] {
        var records: [String: (bestWeight: Double, best1RM: Double)] = [:]
        for workout in workouts {
            for exercise in workout.exercises {
                let name = exercise.name
                guard !name.isEmpty else { continue }
                for set in workingSets(exercise.sets) where set.kg > 0 && set.reps > 0 {
                    let est = oneRepMax(kg: set.kg, reps: set.reps)
                    let current = records[name] ?? (bestWeight: 0, best1RM: 0)
                    records[name] = (bestWeight: max(current.bestWeight, set.kg), best1RM: max(current.best1RM, est))
                }
            }
        }
        return records
    }

    /// True if this completed working set beats the best weight or estimated 1RM recorded in history.
    static func isPR(set: SetLog, exerciseName: String, history: [Workout]) -> Bool {
        guard set.done, set.type != .warmup, set.kg > 0, set.reps > 0, !exerciseName.isEmpty else { return false }
        let target = exerciseName.lowercased()
        var bestWeight = 0.0
        var best1RM = 0.0
        for workout in history {
            for exercise in workout.exercises where exercise.name.lowercased() == target {
                for s in workingSets(exercise.sets) where s.kg > 0 && s.reps > 0 {
                    bestWeight = max(bestWeight, s.kg)
                    best1RM = max(best1RM, oneRepMax(kg: s.kg, reps: s.reps))
                }
            }
        }
        let est = oneRepMax(kg: set.kg, reps: set.reps)
        return set.kg > bestWeight + 0.001 || est > best1RM + 0.001
    }

    /// Readiness score (0–100) from real recovery signals, or nil when no usable data is present.
    static func readinessScore(sleepHours: Double, restingHR: Double, baselineRHR: Double, hrvMs: Double) -> Int? {
        var weightedSum = 0.0
        var totalWeight = 0.0

        if sleepHours > 0 {
            let sleepScore = min(max((sleepHours - 3.0) / 5.0 * 100.0, 0.0), 100.0)
            weightedSum += sleepScore * 0.45
            totalWeight += 0.45
        }

        if restingHR > 0 && baselineRHR > 0 {
            let delta = restingHR - baselineRHR
            let rhrScore = min(max(85.0 - delta * 3.5, 0.0), 100.0)
            weightedSum += rhrScore * 0.30
            totalWeight += 0.30
        }

        if hrvMs > 0 {
            let hrvScore = min(max((hrvMs / 70.0) * 85.0, 20.0), 100.0)
            weightedSum += hrvScore * 0.25
            totalWeight += 0.25
        }

        guard totalWeight > 0 else { return nil }
        return Int(min(max((weightedSum / totalWeight).rounded(), 0), 100))
    }

    /// Workout counts per day arranged in `weeks` columns of 7 days (oldest week first, ending at the week of `now`).
    static func consistencyGrid(dates: [Date], weeks: Int = 12, now: Date = .now, calendar: Calendar = .current) -> [[Int]] {
        guard weeks > 0 else { return [] }
        var countsByDay: [Date: Int] = [:]
        for date in dates {
            let start = calendar.startOfDay(for: date)
            countsByDay[start, default: 0] += 1
        }
        let today = calendar.startOfDay(for: now)
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        guard let gridStart = calendar.date(byAdding: .day, value: -(weeks - 1) * 7, to: currentWeekStart) else { return [] }

        return (0..<weeks).map { week in
            (0..<7).map { dayOffset in
                guard let date = calendar.date(byAdding: .day, value: week * 7 + dayOffset, to: gridStart) else { return 0 }
                return countsByDay[date, default: 0]
            }
        }
    }

    /// Best estimated 1RM per workout session for a given exercise, sorted chronologically.
    static func oneRepMaxSeries(_ workouts: [Workout], exercise: String) -> [Point] {
        let target = exercise.lowercased()
        guard !target.isEmpty else { return [] }
        return workouts
            .sorted { $0.date < $1.date }
            .compactMap { workout -> Point? in
                let best = workout.exercises
                    .filter { $0.name.lowercased() == target }
                    .flatMap { workingSets($0.sets) }
                    .filter { $0.kg > 0 && $0.reps > 0 }
                    .map { oneRepMax(kg: $0.kg, reps: $0.reps) }
                    .max()
                guard let best, best > 0 else { return nil }
                return Point(date: workout.date, value: best)
            }
    }

    /// Weekly total working volume (kg * reps) over the trailing `weeks` weeks.
    static func volumeSeries(_ workouts: [Workout], weeks: Int = 12, now: Date = .now) -> [Point] {
        guard weeks > 0 else { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        guard let start = calendar.date(byAdding: .day, value: -(weeks - 1) * 7, to: currentWeekStart) else { return [] }

        var totals: [Date: Double] = [:]
        for week in 0..<weeks {
            if let bucketDate = calendar.date(byAdding: .day, value: week * 7, to: start) {
                totals[bucketDate] = 0
            }
        }
        for workout in workouts {
            guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: workout.date)?.start,
                  totals[weekStart] != nil else { continue }
            totals[weekStart, default: 0] += volume(workout.exercises)
        }
        return totals
            .map { Point(date: $0.key, value: $0.value) }
            .sorted { $0.date < $1.date }
    }

    static func overloadSuggestion(last: [SetLog]) -> String {
        let done = last.filter(\.done)
        guard let top = done.map(\.kg).max() else { return "Log a session to get a suggestion." }
        let minReps = done.map(\.reps).min() ?? 0
        if top == 0 { return "Try one more rep per set than last time (lowest was \(minReps))." }
        if minReps >= 10 { return "All sets hit \(minReps)+ reps. Try \((top + 2.5).plain) kg if form felt solid." }
        return "Stay at \(top.plain) kg and aim for \(minReps + 1) reps on your lowest set."
    }
}
