import Foundation

#if canImport(ActivityKit)
import ActivityKit

struct RestTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var endTime: Date
        var exerciseName: String
        var totalSeconds: Int
        var startedAt: Date?
    }

    var workoutName: String
}
#endif
