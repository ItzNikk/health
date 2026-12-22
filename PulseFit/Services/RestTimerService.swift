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

    #if canImport(ActivityKit)
    private var currentActivity: Activity<RestTimerAttributes>?
    #endif

    private init() {}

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
            totalSeconds: clamped
        )
        startOrUpdateActivity(state: state, workoutName: workoutName)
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
            totalSeconds: updatedTotal
        )
        updateActivity(state: state)
        #endif
    }

    func skip() {
        clearTask?.cancel()
        clearTask = nil
        endTime = nil

        cancelNotification()

        #if canImport(ActivityKit)
        endActivity(immediate: true)
        #endif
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
                #if canImport(ActivityKit)
                self.endActivity(immediate: false)
                #endif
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
    private func startOrUpdateActivity(state: RestTimerAttributes.ContentState, workoutName: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        if let existing = currentActivity {
            if existing.activityState == .active || existing.activityState == .stale {
                let activityID = existing.id
                let staleDate = state.endTime
                Task.detached {
                    guard let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == activityID }) else { return }
                    let content = ActivityContent(state: state, staleDate: staleDate)
                    await activity.update(content)
                }
                return
            } else {
                currentActivity = nil
            }
        }

        let attributes = RestTimerAttributes(workoutName: workoutName)
        let content = ActivityContent(state: state, staleDate: state.endTime)
        do {
            currentActivity = try Activity<RestTimerAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            // Live Activities may be unavailable on free signing profiles or disabled in Settings.
            currentActivity = nil
        }
    }

    private func updateActivity(state: RestTimerAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard let activityID = currentActivity?.id else { return }
        let staleDate = state.endTime
        Task.detached {
            guard let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == activityID }) else { return }
            let content = ActivityContent(state: state, staleDate: staleDate)
            await activity.update(content)
        }
    }

    private func endActivity(immediate: Bool) {
        let activityID = currentActivity?.id
        currentActivity = nil
        guard let activityID else { return }

        let finalState = RestTimerAttributes.ContentState(
            endTime: .now,
            exerciseName: exerciseName,
            totalSeconds: totalSeconds
        )
        let policy: ActivityUIDismissalPolicy = immediate ? .immediate : .default
        Task.detached {
            guard let activity = Activity<RestTimerAttributes>.activities.first(where: { $0.id == activityID }) else { return }
            let content = ActivityContent(state: finalState, staleDate: nil)
            await activity.end(content, dismissalPolicy: policy)
        }
    }
    #endif
}
