import Foundation
import Observation
import UserNotifications
#if canImport(ActivityKit)
import ActivityKit
#endif

@MainActor
@Observable
final class RestTimerService {
    static let shared = RestTimerService()

    var endTime: Date?
    var exerciseName: String = ""
    var totalSeconds: Int = 90

    var isActive: Bool { endTime != nil }

    private var workoutName: String = "Workout"
    private var clearTask: Task<Void, Never>?
    private static let notificationID = "pulsefit.rest.timer"

    private var startedAt: Date?

    private init() {}

    /// One Live Activity lasts for the whole workout; rest periods update it.
    func startWorkout(name: String, started: Date) {
        workoutName = name
        startedAt = started
        if endTime == nil { showIdle() }
    }

    func endWorkout() {
        skip()
        startedAt = nil
        #if canImport(ActivityKit)
        Task.detached {
            for activity in Activity<RestTimerAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    private func showIdle() {
        #if canImport(ActivityKit)
        push(RestTimerAttributes.ContentState(endTime: .distantPast, exerciseName: exerciseName, totalSeconds: 1, startedAt: startedAt))
        #endif
    }

    func start(seconds: Int, exerciseName: String, workoutName: String = "Workout") {
        let clamped = max(1, seconds)
        let targetEnd = Date.now.addingTimeInterval(TimeInterval(clamped))

        self.totalSeconds = clamped
        self.exerciseName = exerciseName
        self.workoutName = workoutName
        self.endTime = targetEnd

        scheduleNotification(in: TimeInterval(clamped), exerciseName: exerciseName)
        scheduleAutoClear(until: targetEnd)

        #if canImport(ActivityKit)
        let state = RestTimerAttributes.ContentState(
            endTime: targetEnd,
            exerciseName: exerciseName,
            totalSeconds: clamped,
            startedAt: startedAt
        )
        push(state)
        #endif
    }

    func adjust(by delta: Int) {
        guard let currentEnd = endTime else { return }
        let newEnd = currentEnd.addingTimeInterval(TimeInterval(delta))
        let remaining = newEnd.timeIntervalSinceNow

        guard remaining > 0 else {
            skip()
            return
        }

        let updatedTotal = max(1, max(totalSeconds + delta, Int(ceil(remaining))))
        self.totalSeconds = updatedTotal
        self.endTime = newEnd

        scheduleNotification(in: remaining, exerciseName: exerciseName)
        scheduleAutoClear(until: newEnd)

        #if canImport(ActivityKit)
        let state = RestTimerAttributes.ContentState(
            endTime: newEnd,
            exerciseName: exerciseName,
            totalSeconds: updatedTotal,
            startedAt: startedAt
        )
        push(state)
        #endif
    }

    func skip() {
        clearTask?.cancel()
        clearTask = nil
        endTime = nil

        cancelNotification()

        showIdle()
    }

    // MARK: - Auto-clear

    private func scheduleAutoClear(until targetEnd: Date) {
        clearTask?.cancel()
        clearTask = Task { @MainActor [weak self] in
            let delay = targetEnd.timeIntervalSinceNow
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
            }
            guard !Task.isCancelled, let self else { return }
            if let activeEnd = self.endTime, activeEnd <= .now.addingTimeInterval(0.25) {
                self.endTime = nil
                self.clearTask = nil
                self.showIdle()
            }
        }
    }

    // MARK: - Local Notifications

    private func scheduleNotification(in interval: TimeInterval, exerciseName: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])

        let triggerInterval = max(1, interval)
        let body = exerciseName.isEmpty
            ? "Rest complete — next set"
            : "Rest complete — next set: \(exerciseName)"

        Task {
            let settings = await center.notificationSettings()
            var allowed = settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral

            if settings.authorizationStatus == .notDetermined {
                allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            }

            guard allowed else { return }

            let content = UNMutableNotificationContent()
            content.title = "PulseFit"
            content.body = body
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: triggerInterval, repeats: false)
            let request = UNNotificationRequest(
                identifier: Self.notificationID,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    private func cancelNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
    }

    // MARK: - ActivityKit (safe for free Apple ID / Sideloadly)

    #if canImport(ActivityKit)
    private func push(_ state: RestTimerAttributes.ContentState) {
        guard startedAt != nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let stale: Date? = state.endTime > .now ? state.endTime : nil
        let content = ActivityContent(state: state, staleDate: stale)
        if let id = Activity<RestTimerAttributes>.activities.first(where: { $0.activityState == .active || $0.activityState == .stale })?.id {
            Task.detached {
                await Activity<RestTimerAttributes>.activities.first { $0.id == id }?.update(content)
            }
        } else {
            _ = try? Activity<RestTimerAttributes>.request(attributes: RestTimerAttributes(workoutName: workoutName), content: content, pushType: nil)
        }
    }
    #endif
}
