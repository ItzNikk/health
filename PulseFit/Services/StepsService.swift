import CoreMotion
import Observation

/// Today's steps straight from the motion coprocessor. Needs only Motion permission.
@MainActor @Observable
final class StepsService {
    static let shared = StepsService()
    private(set) var steps: Int?
    private(set) var denied = false
    private let pedometer = CMPedometer()
    private var day: Date?

    var enabled: Bool { UserDefaults.standard.bool(forKey: "motionSteps") }

    /// The first call triggers the system permission prompt.
    func start() {
        UserDefaults.standard.set(true, forKey: "motionSteps")
        guard CMPedometer.isStepCountingAvailable() else { denied = true; return }
        let today = Calendar.current.startOfDay(for: .now)
        if day != today { steps = nil; day = today }
        pedometer.stopUpdates()
        Self.listen(pedometer, from: today)
    }

    private nonisolated static func listen(_ pedometer: CMPedometer, from start: Date) {
        pedometer.startUpdates(from: start) { data, error in
            let count = data?.numberOfSteps.intValue
            let failed = error != nil
            Task { @MainActor in
                if let count { StepsService.shared.steps = count }
                StepsService.shared.denied = failed
            }
        }
    }
}
