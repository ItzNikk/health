import Foundation
import UserNotifications

enum Reminders {
    @MainActor
    static func schedule(water: Bool, weigh: Bool, workout: Bool) async -> String {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard water || weigh || workout else { return "Reminders are off." }
        let allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard allowed else { return "Notifications are turned off for PulseFit in Settings." }
        if water { for hour in stride(from: 9, through: 18, by: 3) { add("water\(hour)", "Time for some water", DateComponents(hour: hour, minute: 0)) } }
        if weigh { add("weigh", "Morning weigh-in", DateComponents(hour: 7, minute: 30)) }
        if workout { for day in [2, 4, 6] { add("workout\(day)", "Training day. Even a short session counts.", DateComponents(hour: 18, weekday: day)) } }
        return "Reminders scheduled."
    }

    private static func add(_ id: String, _ body: String, _ when: DateComponents) {
        let content = UNMutableNotificationContent()
        content.title = "PulseFit"
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
    }

    /// Shown only if the person already allowed notifications.
    static func celebrate(_ title: String) {
        let content = UNMutableNotificationContent()
        content.title = "Goal reached 🎉"
        content.body = title
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger))
    }
}
