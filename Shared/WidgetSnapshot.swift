import Foundation

struct WidgetSnapshot: Codable, Sendable {
    static let appGroupID = "group.com.pulsefit.tracker"
    static let storageKey = "pulsefit.widget.snapshot.v1"

    var updatedAt: Date = .now
    var steps: Double = 0
    var stepGoal: Double = 8000
    var calories: Double = 0
    var calorieGoal: Double = 2200
    var protein: Double = 0
    var proteinGoal: Double = 120
    var weightKg: Double = 0
    var goalWeightKg: Double = 0
    var metric: Bool = true
    var streakDays: Int = 0
    var weekWorkouts: Int = 0
    var weeklyTarget: Int = 3
    var sleepHours: Double = 0
    var restingHR: Double = 0

    private static var sharedFileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent("widget-snapshot.json")
    }

    static func load() -> WidgetSnapshot {
        var candidates: [WidgetSnapshot] = []
        let decoder = JSONDecoder()

        if let url = sharedFileURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
            candidates.append(decoded)
        }

        if let shared = UserDefaults(suiteName: appGroupID),
           let data = shared.data(forKey: storageKey),
           let decoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
            candidates.append(decoded)
        }

        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
            candidates.append(decoded)
        }

        return candidates.max { $0.updatedAt < $1.updatedAt } ?? WidgetSnapshot()
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        if let url = Self.sharedFileURL {
            try? data.write(to: url, options: .atomic)
        }
        if let shared = UserDefaults(suiteName: Self.appGroupID) {
            shared.set(data, forKey: Self.storageKey)
            shared.synchronize()
        }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    var formattedWeight: String {
        guard weightKg > 0 else { return "—" }
        let value = metric ? weightKg : weightKg * 2.20462262
        let unit = metric ? "kg" : "lb"
        return String(format: "%.1f %@", value, unit)
    }

    var formattedGoalWeight: String {
        guard goalWeightKg > 0 else { return "No goal" }
        let value = metric ? goalWeightKg : goalWeightKg * 2.20462262
        let unit = metric ? "kg" : "lb"
        return String(format: "Goal %.1f %@", value, unit)
    }

    var stepProgress: Double { stepGoal > 0 ? min(max(steps / stepGoal, 0), 1) : 0 }
    var calorieProgress: Double { calorieGoal > 0 ? min(max(calories / calorieGoal, 0), 1) : 0 }
    var proteinProgress: Double { proteinGoal > 0 ? min(max(protein / proteinGoal, 0), 1) : 0 }
    var workoutProgress: Double { weeklyTarget > 0 ? min(max(Double(weekWorkouts) / Double(weeklyTarget), 0), 1) : 0 }
}
