import CoreMotion
import Observation
import WidgetKit

/// Today's steps straight from the motion coprocessor. Needs only Motion permission.
@MainActor @Observable
final class StepsService {
    static let shared = StepsService()
    private(set) var steps: Int?
    private(set) var denied = false
    private let pedometer = CMPedometer()
    private var day: Date?
    private var lastWidgetPush: Int = -1

    var enabled: Bool { UserDefaults.standard.bool(forKey: "motionSteps") }

    /// The first call triggers the system permission prompt.
    func start() {
        UserDefaults.standard.set(true, forKey: "motionSteps")
        guard CMPedometer.isStepCountingAvailable() else { denied = true; return }
        let today = Calendar.current.startOfDay(for: .now)
        if day != today { steps = nil; day = today; lastWidgetPush = -1 }
        pedometer.stopUpdates()
        Self.listen(pedometer, from: today)
    }

    private func pushWidgetIfNeeded(_ count: Int) {
        if lastWidgetPush < 0 || abs(count - lastWidgetPush) >= 50 {
            lastWidgetPush = count
            var snapshot = WidgetSnapshot.load()
            if Double(count) > snapshot.steps || !Calendar.current.isDateInToday(snapshot.updatedAt) {
                snapshot.steps = Double(count)
                snapshot.updatedAt = .now
                snapshot.save()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    private nonisolated static func listen(_ pedometer: CMPedometer, from start: Date) {
        pedometer.startUpdates(from: start) { data, error in
            let count = data?.numberOfSteps.intValue
            let failed = error != nil
            Task { @MainActor in
                if let count {
                    StepsService.shared.steps = count
                    StepsService.shared.pushWidgetIfNeeded(count)
                }
                StepsService.shared.denied = failed
            }
        }
    }
}
