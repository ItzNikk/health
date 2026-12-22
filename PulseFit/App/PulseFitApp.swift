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
                ContentUnavailableView(
                    "Couldn't Open Your Data",
                    systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("Nothing has been erased. Do not delete the app. Install the previous IPA over this one, then export a backup.\n\n\(error.localizedDescription)")
                )
            }
        }
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @Query private var profiles: [Profile]
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("fontStyle") private var font = "system"
    @AppStorage("accent") private var accent = AccentChoice.ocean.rawValue
    @AppStorage("faceLock") private var faceLock = false
    @State private var unlocked = false
    @State private var showOpeningQuote = false
    @State private var router = Router()

    private var selectedAccent: AccentChoice {
        if accent == "orange" { return .coral }
        return AccentChoice(rawValue: accent) ?? .ocean
    }

    var body: some View {
        Group {
            if profiles.first?.onboarded == true {
                MainTabs()
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: profiles.first?.onboarded == true)
        .environment(router)
        .tint(selectedAccent.color)
        .fontDesign(AppFont.design(font))
        .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        .overlay {
            if faceLock && (!unlocked || phase != .active) {
                LockView { Task { await unlock() } }
                    .transition(.opacity)
            } else if showOpeningQuote && profiles.first?.onboarded == true {
                DailyQuoteOpeningView(quote: DailyQuotes.today()) {
                    withAnimation(.easeOut(duration: 0.35)) { showOpeningQuote = false }
                }
                .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.25), value: unlocked)
        .animation(.easeOut(duration: 0.35), value: showOpeningQuote)
        .task {
            #if DEBUG
            SimulatorSeed.seedIfRequested(context: context)
            #endif
            ExerciseRename.run(context)
            if profiles.first?.onboarded == true {
                StepsService.shared.start()
                WidgetSnapshotWriter.write(context: context)
                showOpeningQuote = true
                Task {
                    await HealthService.shared.syncIfEnabled(context: context)
                    await GoogleHealth.autoSyncIfNeeded(context: context, minInterval: 60)
                    WidgetSnapshotWriter.write(context: context)
                }
            }
            if faceLock { await unlock() }
        }
        .task(id: showOpeningQuote) {
            guard showOpeningQuote else { return }
            do {
                try await Task.sleep(for: .seconds(2.2))
                await MainActor.run {
                    withAnimation(.easeOut(duration: 0.35)) { showOpeningQuote = false }
                }
            } catch {
                // Cancelled early by user tap or view lifecycle.
            }
        }
        .onChange(of: profiles.first?.onboarded == true) { _, ready in
            if ready {
                StepsService.shared.start()
                WidgetSnapshotWriter.write(context: context)
            }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .background {
                unlocked = false
                showOpeningQuote = false
            }
            if newPhase == .active, profiles.first?.onboarded == true {
                StepsService.shared.start()
                Task {
                    await HealthService.shared.syncIfEnabled(context: context)
                    await GoogleHealth.autoSyncIfNeeded(context: context, minInterval: 60)
                    GoalEngine.evaluate(context: context)
                    WidgetSnapshotWriter.write(context: context)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        ZStack {
            CanvasBackdrop(mood: .current())
            VStack(spacing: 22) {
                IconTile(systemImage: "lock.fill", color: CardPalette.indigo.tileColor, size: 72, symbolScale: 0.48)
                    .scaleEffect(pulse && !reduceMotion ? 1.06 : 1)
                    .shadow(color: CardPalette.indigo.tileColor.opacity(0.35), radius: 20, y: 8)
                VStack(spacing: 6) {
                    Text("PulseFit Is Locked")
                        .font(.detailTitle)
                        .foregroundStyle(Color.ink)
                    BalancedText {
                        Text("Authenticate with Face ID or your passcode to view your health data.")
                            .font(.cardDetail)
                            .foregroundStyle(Color.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 32)
                Button(action: unlock) {
                    Label("Unlock PulseFit", systemImage: "faceid")
                        .font(.buttonLabel)
                        .frame(minWidth: 180, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

enum AppTab: Hashable { case home, workouts, profile, insights, coach, settings, search, dashboard
    var isTab: Bool { [.dashboard, .home, .workouts, .profile, .settings, .search].contains(self) }
}

extension AppTab: Identifiable {
    var id: Self { self }
}

@MainActor @Observable
final class Router {
    var tab: AppTab = Router.startTab

    static var startTab: AppTab {
        switch UserDefaults.standard.string(forKey: "startTab") {
        case "home": .home
        case "workouts": .workouts
        case "profile": .profile
        default: .dashboard
        }
    }
}

struct MainTabs: View {
    @Environment(Router.self) private var router
    @State private var screen: AppTab?

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Health", systemImage: "heart", value: AppTab.dashboard) { HomeView().modifier(ResumeBar()) }
            Tab("Home", systemImage: "house", value: AppTab.home) { FeedView().modifier(ResumeBar()) }
            Tab("Workout", systemImage: "dumbbell", value: AppTab.workouts) { WorkoutsView().modifier(ResumeBar()) }
            Tab("Profile", systemImage: "person", value: AppTab.profile) { ProfileView().modifier(ResumeBar()) }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) { SettingsView(embedded: true) }
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) { GlobalSearchView() }
        }
        .tabBarMinimizeBehavior(.never)
        // Any route outside the main tab bar opens as a sheet.
        .onChange(of: router.tab) { old, new in
            guard !new.isTab else { return }
            screen = new
            router.tab = old.isTab ? old : .home
        }
        .sheet(item: $screen) { item in
            Group {
                switch item {
                case .insights: InsightsView()
                case .coach: CoachView()
                case .settings: SettingsView()
                default: EmptyView()
                }
            }
            .presentationDragIndicator(.visible)
        }
        .sensoryFeedback(.selection, trigger: router.tab)
    }
}

enum AppFont {
    static func design(_ raw: String) -> Font.Design {
        switch raw {
        case "rounded": .rounded
        case "serif": .serif
        case "mono": .monospaced
        default: .default
        }
    }
}

struct DailyQuoteOpeningView: View {
    let quote: DailyQuote
    let dismiss: () -> Void
    @State private var barProgress: CGFloat = 0

    var body: some View {
        ZStack {
            Color.appCanvas.opacity(0.98).ignoresSafeArea()
            VStack(spacing: 22) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(Color.inkSecondary)

                Rectangle()
                    .fill(Color.cardBorder)
                    .frame(width: 36, height: 1)

                Text("“\(quote.text)”")
                    .font(.system(size: 22, weight: .regular))
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 32)

                VStack(spacing: 6) {
                    Text("— \(quote.author)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.inkSecondary)
                    if quote.isGita {
                        Text("BHAGAVAD GITA")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(Color.warning)
                    }
                }

                Capsule()
                    .fill(Color.cardBorder)
                    .frame(width: 96, height: 2.5)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Color.actionBlue)
                            .frame(width: 96 * barProgress, height: 2.5)
                    }
                    .padding(.top, 16)
            }
        }
        .contentShape(.rect)
        .onTapGesture(perform: dismiss)
        .onAppear {
            withAnimation(.linear(duration: 2.1)) {
                barProgress = 1
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Dismisses automatically or tap to continue.")
    }
}
