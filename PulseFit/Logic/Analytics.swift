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

    static func volume(_ exercises: [ExerciseLog]) -> Double {
        exercises.flatMap(\.sets).filter(\.done).reduce(0) { $0 + $1.kg * Double($1.reps) }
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
