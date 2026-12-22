import SwiftUI
import SwiftData
import LocalAuthentication

@main
struct PulseFitApp: App {
    var body: some Scene {
        WindowGroup {
            switch Store.shared {
            case .success(let container):
                RootView().modelContainer(container)
            case .failure(let error):
                // The database is never deleted or recreated on failure.
                ContentUnavailableView("Couldn't open your data", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("Nothing has been erased. Do not delete the app. Install the previous IPA over this one, then export a backup.\n\n\(error.localizedDescription)"))
            }
        }
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @Query private var profiles: [Profile]
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("accent") private var accent = AccentChoice.orange.rawValue
    @AppStorage("faceLock") private var faceLock = false
    @State private var unlocked = false
    @State private var router = Router()

    var body: some View {
        Group {
            if profiles.first?.onboarded == true {
                MainTabs()
            } else {
                OnboardingView()
            }
        }
        .environment(router)
        .tint((AccentChoice(rawValue: accent) ?? .orange).color)
        .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        .overlay {
            if faceLock && (!unlocked || phase != .active) {
                LockView { Task { await unlock() } }
            }
        }
        .task {
            if faceLock { await unlock() }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .background { unlocked = false }
            if newPhase == .active, profiles.first?.onboarded == true {
                Task {
                    await HealthService.shared.syncIfEnabled(context: context)
                    try? await GoogleHealth.sync(context: context)
                    GoalEngine.evaluate(context: context)
                    await CoachService.weeklyReviewIfDue(context: context)
                }
            }
        }
    }

    private func unlock() async {
        unlocked = await Self.authenticate()
    }

    nonisolated static func authenticate() async -> Bool {
        let auth = LAContext()
        // Falls back to the device passcode if Face ID is unavailable.
        return (try? await auth.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock PulseFit")) ?? false
    }
}

struct LockView: View {
    let unlock: () -> Void
    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.fill").font(.largeTitle)
                Text("PulseFit is locked").font(Theme.title)
                Button("Unlock", action: unlock).buttonStyle(.glassProminent)
            }
        }
    }
}

enum AppTab: Hashable { case home, insights, workouts, coach }

@MainActor @Observable
final class Router {
    var tab: AppTab = .home
}

struct MainTabs: View {
    @Environment(Router.self) private var router
    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) { HomeView() }
            Tab("Insights", systemImage: "chart.xyaxis.line", value: AppTab.insights) { InsightsView() }
            Tab("Workouts", systemImage: "dumbbell.fill", value: AppTab.workouts) { WorkoutsView() }
            Tab("Coach", systemImage: "sparkles", value: AppTab.coach) { CoachView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sensoryFeedback(.selection, trigger: router.tab)
    }
}
