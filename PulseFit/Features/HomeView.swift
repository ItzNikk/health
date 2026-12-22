import SwiftUI
import SwiftData

enum DashboardSection: String, CaseIterable, Identifiable {
    case weight, activity, streak, week, suggestions
    var id: String { rawValue }

    var title: String {
        switch self {
        case .weight: "Weight and goal"
        case .activity: "Steps, energy, and sleep"
        case .streak: "Streak and consistency"
        case .week: "This week"
        case .suggestions: "Today's suggestions"
        }
    }

    var symbol: String {
        switch self {
        case .weight: "scalemass.fill"
        case .activity: "figure.walk"
        case .streak: "flame.fill"
        case .week: "calendar.badge.clock"
        case .suggestions: "sparkles"
        }
    }

    var palette: CardPalette {
        switch self {
        case .weight: .indigo
        case .activity: .mint
        case .streak: .sunset
        case .week: .lavender
        case .suggestions: .solar
        }
    }
}

enum QuickSheet: String, Identifiable {
    case weight, measurement, workout, settings, customize
    var id: String { rawValue }
}

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Router.self) private var router
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query private var healthDays: [HealthDay]

    @State private var sheet: QuickSheet?
    @State private var celebration = 0
    @State private var toast: String?
    @State private var syncing = false
    @State private var heartBeat = false

    private var health: HealthService { .shared }
    private var profile: Profile? { profiles.first }
    private var units: Units { Units(metric: profile?.metric ?? true) }
    private var todayHealth: HealthDay? { healthDays.first { Calendar.current.isDateInToday($0.date) } }
    private var liveSteps: Double { max(todayHealth?.steps ?? 0, Double(StepsService.shared.steps ?? 0)) }
    private var weekWorkouts: [Workout] { workouts.filter { $0.date > Date.now.addingTimeInterval(-7 * Analytics.day) } }
    private var streakDays: Int { Analytics.streak(workouts.map(\.date)) }
    private var sections: [DashboardSection] {
        (profile?.dashboard ?? "").split(separator: ",")
            .compactMap { DashboardSection(rawValue: String($0)) }
            .filter { $0 != .activity } // Shown in the hero tile and recovery grid (avoids duplicates).
    }

    private var syncStatusLine: String {
        if syncing || health.syncing { return "Syncing health data…" }
        let dates = [health.lastSync, GoogleHealth.lastSyncDate].compactMap { $0 }
        if let latest = dates.max() {
            return "Synced \(latest.formatted(.relative(presentation: .named)))"
        }
        if (StepsService.shared.steps ?? 0) > 0 {
            return "Live motion steps · Connect Health for calories & sleep"
        }
        return "No health source synced yet"
    }

    private var hasSyncedToday: Bool {
        let cal = Calendar.current
        return health.lastSync.map { cal.isDateInToday($0) } == true
            || GoogleHealth.lastSyncDate.map { cal.isDateInToday($0) } == true
            || (StepsService.shared.steps ?? 0) > 0
    }

    private var baselineRestingHR: Double {
        let cutoff = Date.now.addingTimeInterval(-30 * Analytics.day)
        let prior = healthDays
            .filter { $0.date >= cutoff && !Calendar.current.isDateInToday($0.date) && $0.restingHR > 0 }
            .map(\.restingHR)
        if !prior.isEmpty { return Analytics.average(prior) }
        let any = healthDays.filter { $0.restingHR > 0 }.map(\.restingHR)
        return Analytics.average(any)
    }

    private var readinessScore: Int? {
        Analytics.readinessScore(
            sleepHours: todayHealth?.sleepHours ?? 0,
            restingHR: todayHealth?.restingHR ?? 0,
            baselineRHR: baselineRestingHR,
            hrvMs: health.todayExtras.hrvMs
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 18) {
                    heroRings
                        .staggeredAppear(index: 0)

                    weekStrip
                        .staggeredAppear(index: 1)

                    readinessGrid
                        .staggeredAppear(index: 2)

                    quickActions
                        .staggeredAppear(index: 3)

                    ForEach(Array(sections.enumerated()), id: \.element.id) { index, kind in
                        section(kind)
                            .staggeredAppear(index: index + 4)
                    }

                    appleHealthCard
                        .staggeredAppear(index: sections.count + 4)

                    linksCard
                        .staggeredAppear(index: sections.count + 5)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen()
            .refreshable {
                StepsService.shared.start()
                await HealthService.shared.syncIfEnabled(context: context)
                await GoogleHealth.autoSyncIfNeeded(context: context, minInterval: 0)
                WidgetSnapshotWriter.write(context: context)
                showToast("Health updated")
            }
            .navigationTitle("Today")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Customize Dashboard", systemImage: "slider.horizontal.3") { sheet = .customize }
                    Button("Settings", systemImage: "gearshape") { sheet = .settings }
                }
            }
            .overlay(alignment: .top) {
                if let toast {
                    StatusPill(text: toast, symbol: "checkmark.circle.fill", color: .success)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.surface, in: .capsule)
                        .overlay(Capsule().strokeBorder(Color.cardBorder, lineWidth: 1))
                        .shadow(color: .black.opacity(0.24), radius: 12, y: 4)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay(CelebrationBurst(trigger: celebration))
            .sheet(item: $sheet) { item in sheetContent(item) }
            .sensoryFeedback(.success, trigger: celebration)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    heartBeat = true
                }
            }
        }
    }

    // MARK: - 7-Day Week Strip

    private var weekStrip: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let workoutDays = Set(workouts.map { calendar.startOfDay(for: $0.date) })
        let days = (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset - 6, to: today)
        }
        let target = max(profile?.workoutsPerWeek ?? 3, 1)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.metricCaption)
                    .foregroundStyle(Color.inkSecondary)
                Spacer()
                if streakDays > 0 {
                    StatusPill(text: "\(streakDays)d streak", symbol: "flame.fill", color: .warning)
                } else {
                    Text("\(weekWorkouts.count)/\(target) this week")
                        .font(.metricCaption)
                        .foregroundStyle(Color.inkSecondary)
                        .monospacedDigit()
                }
            }

            HStack(spacing: 6) {
                ForEach(days, id: \.self) { day in
                    let isToday = calendar.isDateInToday(day)
                    let trained = workoutDays.contains(day)
                    let weekday = day.formatted(.dateTime.weekday(.narrow))
                    let dayNumber = calendar.component(.day, from: day)

                    VStack(spacing: 6) {
                        Text(weekday)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isToday ? Color.success : Color.inkSecondary)

                        Text("\(dayNumber)")
                            .font(.subheadline.weight(isToday ? .bold : .semibold))
                            .monospacedDigit()
                            .foregroundStyle(isToday ? Color.onOwnContent : Color.ink)
                            .frame(width: 34, height: 34)
                            .background(
                                Circle()
                                    .fill(isToday ? Color.ownContent : (trained ? Color.success.opacity(0.16) : Color.elevatedSurface))
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(trained && !isToday ? Color.success.opacity(0.55) : Color.clear, lineWidth: 1)
                            )

                        Circle()
                            .fill(trained ? Color.success : Color.cardBorder.opacity(0.5))
                            .frame(width: 5, height: 5)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(trained ? "workout logged" : "no workout")")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 0.75))
    }

    // MARK: - Apple Editorial Hero Tile (Live Real Data Only)

    private var heroRings: some View {
        let steps = liveSteps
        let stepGoal = profile?.stepGoal ?? 0
        let activeBurn = todayHealth?.activeKcal ?? 0
        let totalBurn = activeBurn + (todayHealth?.restingKcal ?? 0)
        let sleep = todayHealth?.sleepHours ?? 0
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(hasSyncedToday ? Color(hex: 0x30D158) : Color.white.opacity(0.35))
                        .frame(width: 7, height: 7)
                    Text(syncStatusLine)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button {
                    Task {
                        syncing = true
                        StepsService.shared.start()
                        await HealthService.shared.syncIfEnabled(context: context)
                        await GoogleHealth.autoSyncIfNeeded(context: context, minInterval: 0)
                        WidgetSnapshotWriter.write(context: context)
                        syncing = false
                        showToast("Health updated")
                    }
                } label: {
                    Label(syncing ? "Syncing" : "Sync", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0x0071E3), in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(syncing)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("STEPS TODAY")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(Color.white.opacity(0.6))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(steps > 0 ? Int(steps).formatted() : "0")
                        .font(.system(size: 46, weight: .semibold).monospacedDigit())
                        .tracking(-1.0)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    if stepGoal > 0 {
                        Text("/ \(Int(stepGoal).formatted())")
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                }
            }

            if stepGoal > 0 {
                GeometryReader { geo in
                    let pct = min(max(steps / stepGoal, 0), 1)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(Color(hex: 0x2997FF)).frame(width: geo.size.width * pct)
                    }
                }
                .frame(height: 5)
            }

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 0.75)

            HStack(spacing: 12) {
                heroMetric(label: "Active", value: activeBurn > 0 ? "\(Int(activeBurn.rounded())) kcal" : "—")
                heroMetric(label: "Total Burn", value: totalBurn > 0 ? "\(Int(totalBurn.rounded())) kcal" : "—")
                heroMetric(label: "Sleep", value: sleep > 0 ? "\(sleep.clean) h" : "—")
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0x1D1D1F), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75))
    }

    private func heroMetric(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.6))
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ringColumn(
        _ title: String,
        _ value: Double,
        _ goal: Double,
        _ symbol: String,
        _ color: Color,
        _ secondary: Color,
        suffix: String
    ) -> some View {
        VStack(spacing: 8) {
            AnimatedRing(
                progress: goal > 0 ? value / goal : 0,
                color: color,
                secondaryColor: secondary,
                lineWidth: 9,
                symbol: symbol
            )
            Text(title)
                .font(.metricCaption)
                .foregroundStyle(Color.ink)
            Text(value > 0 ? "\(value.clean)\(suffix.isEmpty ? "" : " \(suffix)")" : "—")
                .font(.rowDetail)
                .foregroundStyle(Color.ink)
                .contentTransition(.numericText())
            Text(goal > 0 ? "of \(goal.clean)" : "No goal")
                .font(.caption2)
                .foregroundStyle(Color.inkSecondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(value.clean) of \(goal.clean)\(suffix.isEmpty ? "" : " \(suffix)")")
    }

    private func ringRow(
        _ title: String,
        _ value: Double,
        _ goal: Double,
        _ symbol: String,
        _ color: Color,
        _ secondary: Color,
        unit: String
    ) -> some View {
        HStack(spacing: 14) {
            AnimatedRing(progress: goal > 0 ? value / goal : 0, color: color, secondaryColor: secondary, lineWidth: 8, symbol: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.rowTitle).foregroundStyle(Color.ink)
                Text("\(value > 0 ? value.clean : "—") / \(goal > 0 ? goal.clean : "—")\(unit.isEmpty ? "" : " \(unit)")")
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Readiness & Recovery 2×2 Grid

    private var readinessGrid: some View {
        let extras = health.todayExtras
        let cols = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        let sleep = todayHealth?.sleepHours ?? 0
        let rhr = todayHealth?.restingHR ?? 0
        let activeEnergy = todayHealth?.activeKcal ?? 0

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Readiness & Recovery")
                    .font(.sectionLabel)
                    .foregroundStyle(Color.inkSecondary)
                Spacer()
                if readinessScore == nil {
                    NavigationLink { HealthHubView() } label: {
                        Text("Connect Health")
                            .font(.metricCaption)
                            .foregroundStyle(Color.info)
                    }
                }
            }
            .padding(.horizontal, 2)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 12) {
                readinessTile(
                    title: "Readiness",
                    value: readinessScore.map { "\($0)" } ?? "—",
                    subtitle: readinessScore.map(readinessLabel) ?? "Connect Health",
                    symbol: "bolt.heart.fill",
                    accent: readinessAccent(readinessScore),
                    isEmptyLink: readinessScore == nil
                )
                readinessTile(
                    title: "Sleep",
                    value: sleep > 0 ? "\(sleep.clean) h" : "—",
                    subtitle: sleep > 0 ? "Night ending today" : "No sleep logged",
                    symbol: "bed.double.fill",
                    accent: .sleepAccent
                )
                readinessTile(
                    title: "Resting HR",
                    value: rhr > 0 ? "\(rhr.clean) bpm" : "—",
                    subtitle: extras.hrvMs > 0 ? "HRV \(extras.hrvMs.clean) ms" : (rhr > 0 ? "Latest resting avg" : "No HR data"),
                    symbol: "waveform.path.ecg",
                    accent: .healthAccent
                )
                readinessTile(
                    title: "Energy",
                    value: activeEnergy > 0 ? "\(activeEnergy.clean) kcal" : "—",
                    subtitle: activeEnergy > 0 ? "Active today" : "No active kcal",
                    symbol: "flame.fill",
                    accent: .warning
                )
            }
        }
    }

    private func readinessLabel(_ score: Int) -> String {
        switch score {
        case 80...: "Primed to push"
        case 60..<80: "Ready to train"
        default: "Take it lighter"
        }
    }

    private func readinessAccent(_ score: Int?) -> Color {
        guard let score else { return .inkSecondary }
        switch score {
        case 80...: return .success
        case 60..<80: return .info
        default: return .warning
        }
    }

    @ViewBuilder
    private func readinessTile(
        title: String,
        value: String,
        subtitle: String,
        symbol: String,
        accent: Color,
        isEmptyLink: Bool = false
    ) -> some View {
        let tileContent = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 28, height: 28)
                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.metricCaption)
                    .foregroundStyle(Color.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }

            Text(value)
                .font(.statNumber)
                .foregroundStyle(value == "—" ? Color.inkSecondary : Color.ink)
                .contentTransition(.numericText())

            Text(subtitle)
                .font(.note)
                .foregroundStyle(isEmptyLink ? Color.info : Color.inkSecondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 0.75))

        if isEmptyLink {
            NavigationLink { HealthHubView() } label: { tileContent }
                .buttonStyle(.plain)
        } else {
            tileContent
                .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Quick Actions (Liquid Glass Control Layer)

    private var quickActions: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    action("Weight", "scalemass.fill") { sheet = .weight }
                    action("Workout", "figure.run") { sheet = .workout }
                    action("Measure", "ruler.fill") { sheet = .measurement }
                    action("Coach", "sparkles") { router.tab = .coach }
                }
                .padding(.vertical, 2)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func action(_ title: String, _ symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol)
                .font(.cardTitle)
                .frame(minHeight: 40)
        }
        .buttonStyle(.glass)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: - Apple Health Live Card

    private var appleHealthCard: some View {
        NavigationLink {
            HealthHubView()
        } label: {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                IconTile(
                    systemImage: health.syncing ? "arrow.triangle.2.circlepath" : "heart.fill",
                    color: CardPalette.health.tileColor,
                    size: 40,
                    symbolScale: 0.52
                )
                .symbolEffect(.pulse, isActive: heartBeat && !reduceMotion && !health.syncing)
                .symbolEffect(.rotate, isActive: health.syncing && !reduceMotion)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Apple Health")
                        .font(.cardTitle)
                        .foregroundStyle(Color.ink)
                    Text(healthSummaryText)
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                }

                Spacer(minLength: 4)

                if health.enabled {
                    StatusPill(
                        text: health.syncing ? "Syncing" : "Connected",
                        symbol: health.syncing ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill",
                        color: .success
                    )
                } else {
                    StatusPill(text: "Connect", symbol: "plus.circle.fill", color: .healthAccent)
                }
            }
            .colorfulCard(.health, cornerRadius: 22, padding: 14)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Apple Health read and write settings and live synced metrics.")
    }

    private var healthSummaryText: String {
        if health.syncing { return "Syncing latest on-device data…" }
        var parts: [String] = []
        if health.enabled {
            parts.append(health.lastSync.map { "Apple Health synced \($0.formatted(date: .omitted, time: .shortened))" } ?? "Apple Health connected")
        }
        if GoogleHealth.connected {
            parts.append(GoogleHealth.lastSyncDate.map { "Google Health \($0.formatted(date: .omitted, time: .shortened))" } ?? "Google Health connected")
        }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        return "Connect Apple Health or Google Health for real steps, calories & sleep."
    }

    // MARK: - Actions

    private func showToast(_ text: String) {
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) { toast = text }
        Task {
            try? await Task.sleep(for: .seconds(2.1))
            if toast == text {
                withAnimation(.smooth(duration: 0.25)) { toast = nil }
            }
        }
    }

    // MARK: - Customizable Dashboard Sections

    @ViewBuilder private func section(_ kind: DashboardSection) -> some View {
        switch kind {
        case .weight:
            tap { WeightView() } label: { weightCard }
        case .activity:
            let cols = dynamicTypeSize.isAccessibilitySize ? 1 : 2
            tap { HealthHubView() } label: { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 12) {
                StatCard(
                    title: "Steps",
                    value: dash(liveSteps),
                    detail: "goal \((profile?.stepGoal ?? 8000).clean)",
                    symbol: "figure.walk",
                    palette: .mint
                )
                StatCard(
                    title: "Total Burn",
                    value: dash((todayHealth?.activeKcal ?? 0) + (todayHealth?.restingKcal ?? 0)),
                    detail: "active \(dash(todayHealth?.activeKcal)) kcal",
                    symbol: "flame.fill",
                    palette: .sunset
                )
            } }
        case .streak:
            let cols = dynamicTypeSize.isAccessibilitySize ? 1 : 2
            tap { HistoryScreen() } label: { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: cols), spacing: 12) {
                StatCard(
                    title: "Streak",
                    value: "\(streakDays) days",
                    detail: streakDays > 0 ? "Keep it alive" : "Log a workout to start",
                    symbol: "bolt.fill",
                    palette: .sunset
                )
                StatCard(
                    title: "Consistency",
                    value: "\(Analytics.consistency(workouts.map(\.date), perWeek: profile?.workoutsPerWeek ?? 3))%",
                    detail: "Last 4 weeks",
                    symbol: "checkmark.seal.fill",
                    palette: .mint
                )
            } }
        case .week:
            let target = max(profile?.workoutsPerWeek ?? 3, 1)
            let progress = min(Double(weekWorkouts.count) / Double(target), 1)
            let minutes = weekWorkouts.reduce(0) { $0 + $1.minutes }
            let volume = weekWorkouts.reduce(0) { $0 + Analytics.volume($1.exercises) }
            tap { HistoryScreen() } label: { VStack(alignment: .leading, spacing: 12) {
                AdaptiveStack(alignment: .leading, spacing: 10) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        IconTile(systemImage: "calendar.badge.clock", color: CardPalette.lavender.tileColor, size: 30)
                    }
                    Text("This Week")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                    Spacer(minLength: 4)
                    StatusPill(
                        text: "\(weekWorkouts.count)/\(target)",
                        symbol: progress >= 1 ? "checkmark.circle.fill" : "figure.run",
                        color: CardPalette.lavender.accent
                    )
                }
                ProgressView(value: progress)
                    .tint(CardPalette.lavender.tileColor)
                Text("\(minutes.clean) min · \(units.weightText(volume)) volume")
                    .font(.rowDetail)
                    .foregroundStyle(Color.ink)
                if let last = workouts.first {
                    Text("Latest: \(last.name) · \(last.date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .colorfulCard(.lavender) }
        case .suggestions:
            VStack(alignment: .leading, spacing: 10) {
                AdaptiveStack(alignment: .leading, spacing: 10) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        IconTile(systemImage: "sparkles", color: CardPalette.solar.tileColor, size: 30)
                    }
                    Text("Today's Focus")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                }
                ForEach(suggestions, id: \.self) { item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "sparkle")
                            .font(.metricCaption)
                            .foregroundStyle(CardPalette.solar.accent)
                            .padding(.top, 3)
                            .accessibilityHidden(true)
                        Text(item)
                            .font(.cardDetail)
                            .foregroundStyle(Color.ink)
                    }
                }
            }
            .colorfulCard(.solar)
        }
    }

    private func tap<D: View, L: View>(@ViewBuilder _ destination: @escaping () -> D, @ViewBuilder label: () -> L) -> some View {
        NavigationLink(destination: destination, label: label)
            .buttonStyle(PressableStyle())
    }

    private func dash(_ value: Double?) -> String {
        guard let value, value > 0 else { return "—" }
        return value.clean
    }

    private var weightCard: some View {
        let trend = Analytics.weightTrend(weights.map { Point(date: $0.date, value: $0.kg) })
        let goal = profile?.goalWeightKg ?? 0
        return AdaptiveStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                AdaptiveStack(alignment: .leading, spacing: 8) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        IconTile(systemImage: "scalemass.fill", color: CardPalette.indigo.tileColor, size: 28)
                    }
                    Text("Weight & Goal")
                        .font(.metricCaption)
                        .foregroundStyle(CardPalette.indigo.accent)
                }
                Text(trend.map { units.weightText($0.current) } ?? "—")
                    .font(.statNumber)
                    .foregroundStyle(trend == nil ? Color.inkSecondary : Color.ink)
                    .contentTransition(.numericText())
                if let trend, let previous = trend.previous {
                    let delta = trend.current - previous
                    StatusPill(
                        text: "vs prev \(signed(delta))",
                        symbol: delta <= 0 ? "arrow.down.right" : "arrow.up.right",
                        color: CardPalette.indigo.accent
                    )
                } else if trend == nil {
                    Text("No weigh-ins yet")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                if goal > 0 {
                    Text("Goal \(units.weightText(goal))")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                if trend?.lastIsFluctuation == true {
                    Text("Today sits away from your 7-day average. Short-term swings are normal.")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            Spacer(minLength: 4)
            if goal > 0, let trend, let start = weights.first?.kg {
                AnimatedRing(
                    progress: Analytics.goalProgress(start: start, current: trend.average7, goal: goal),
                    color: CardPalette.indigo.tileColor,
                    secondaryColor: .success,
                    symbol: "target"
                )
            }
        }
        .colorfulCard(.indigo)
    }

    private func signed(_ kg: Double) -> String {
        (kg > 0 ? "+" : "") + units.weightText(kg)
    }

    private var suggestions: [String] {
        var list: [String] = []
        if weights.last.map({ !Calendar.current.isDateInToday($0.date) }) ?? true {
            list.append("Weigh in under similar conditions to keep your trend accurate.")
        }
        if let sleep = todayHealth?.sleepHours, sleep > 0, sleep < 6 {
            list.append("Short night (\(sleep.clean) h). A lighter session is smart today.")
        }
        if weekWorkouts.count < (profile?.workoutsPerWeek ?? 3) {
            list.append("\((profile?.workoutsPerWeek ?? 3) - weekWorkouts.count) workout(s) left in your weekly target.")
        }
        if list.isEmpty { list.append("You're on track. Rest counts too.") }
        return list
    }

    // MARK: - Explore Links Card

    private var linksCard: some View {
        VStack(spacing: 2) {
            Text("Explore")
                .font(.sectionTitle)
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 6)
            link("Weight History", "chart.line.uptrend.xyaxis", CardPalette.indigo.tileColor) { WeightView() }
            Divider()
            link("Measurements & Photos", "ruler.fill", CardPalette.berry.tileColor) { MeasurementsView() }
            Divider()
            link("Goals & Badges", "trophy.fill", CardPalette.solar.tileColor) { GoalsView() }
            Divider()
            link("Apple Health Hub", "heart.fill", CardPalette.health.tileColor) { HealthHubView() }
            Divider()
            link("Google Health", "waveform.path.ecg", CardPalette.ocean.tileColor) { GoogleHealthSettings() }
            Divider()
            link("Timeline & Search", "clock.arrow.circlepath", CardPalette.ocean.tileColor) { HistoryScreen() }
        }
        .colorfulCard(.neutral)
    }

    private func link<Destination: View>(_ title: String, _ symbol: String, _ color: Color, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 12) {
                if !dynamicTypeSize.isAccessibilitySize {
                    IconTile(systemImage: symbol, color: color, size: 30)
                }
                Text(title)
                    .font(.rowTitle)
                    .foregroundStyle(Color.ink)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.inkSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 46)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func sheetContent(_ item: QuickSheet) -> some View {
        switch item {
        case .weight: LogWeightSheet()
        case .measurement: LogMeasurementSheet()
        case .workout: WorkoutEditor(routine: nil)
        case .settings: SettingsView()
        case .customize: CustomizeView()
        }
    }
}

struct CustomizeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @State private var order: [DashboardSection] = []
    @State private var visible: Set<DashboardSection> = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(order) { item in
                        Toggle(isOn: Binding(
                            get: { visible.contains(item) },
                            set: { on in if on { _ = visible.insert(item) } else { _ = visible.remove(item) } }
                        )) {
                            HStack(spacing: 12) {
                                IconTile(systemImage: item.symbol, color: item.palette.tileColor, size: 28)
                                Text(item.title).font(.rowTitle)
                            }
                        }
                    }
                    .onMove { order.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Drag rows to reorder and toggle which sections appear on Today.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Today")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        profiles.first?.dashboard = order.filter { visible.contains($0) }.map(\.rawValue).joined(separator: ",")
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                let shown = (profiles.first?.dashboard ?? "").split(separator: ",").compactMap { DashboardSection(rawValue: String($0)) }
                visible = Set(shown)
                order = shown + DashboardSection.allCases.filter { !shown.contains($0) }
            }
        }
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
