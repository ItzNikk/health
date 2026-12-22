import SwiftUI
import SwiftData

struct HealthHubView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var healthDays: [HealthDay]
    @State private var message = ""
    @State private var heartPulse = false
    @State private var syncBurst = 0

    private var health: HealthService { .shared }
    private var today: HealthDay? { healthDays.first { Calendar.current.isDateInToday($0.date) } }
    private var extras: HealthExtraDay { health.todayExtras }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                heroBanner
                    .staggeredAppear(index: 0)

                if !message.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        IconTile(systemImage: "info.circle.fill", color: CardPalette.health.tileColor, size: 26)
                        Text(message)
                            .font(.note)
                            .foregroundStyle(Color.ink)
                    }
                    .colorfulCard(.health, cornerRadius: 20, padding: 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                todaySnapshot
                    .staggeredAppear(index: 1)

                autoWriteControls
                    .staggeredAppear(index: 2)

                writePermissionsCard
                    .staggeredAppear(index: 3)

                readCategoriesCard
                    .staggeredAppear(index: 4)

                recentActivityCard
                    .staggeredAppear(index: 5)

                Text("PulseFit syncs directly with Apple Health on this iPhone when you open the app or tap Sync Now. If a sideloaded build with a free Apple ID reports a missing HealthKit permission, every other feature still works.")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding(20)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen(mood: .golden)
        .navigationTitle("Apple Health")
        .navigationBarTitleDisplayMode(.large)
        .overlay(CelebrationBurst(trigger: syncBurst))
        .sensoryFeedback(.success, trigger: syncBurst)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                heartPulse = true
            }
        }
    }

    // MARK: - Hero Banner

    private var heroBanner: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(alignment: .leading, spacing: 16) {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                Image(systemName: health.syncing ? "arrow.triangle.2.circlepath" : "heart.fill")
                    .font(.symbolHero)
                    .foregroundStyle(.white)
                    .symbolEffect(.pulse, isActive: heartPulse && !reduceMotion && !health.syncing)
                    .symbolEffect(.rotate, isActive: health.syncing && !reduceMotion)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(health.enabled ? "Apple Health Connected" : "Connect Apple Health")
                        .font(.detailTitle)
                        .foregroundStyle(.white)
                    Text(health.syncing ? "Reading your latest trends…" : health.status)
                        .font(.cardDetail)
                        .foregroundStyle(Color.white.opacity(0.92))
                }
            }

            HStack(spacing: 8) {
                bannerChip(
                    symbol: "arrow.down.circle.fill",
                    text: health.lastSync.map { "Synced \($0.formatted(date: .omitted, time: .shortened))" } ?? "Never synced"
                )
                bannerChip(
                    symbol: "arrow.up.circle.fill",
                    text: "\(health.authorizedWriteCount)/\(HealthCategory.writableCases.count) writes allowed"
                )
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)

            if !health.cache.lastWriteSummary.isEmpty {
                Label(health.cache.lastWriteSummary, systemImage: "checkmark.seal.fill")
                    .font(.note)
                    .foregroundStyle(Color.white.opacity(0.94))
            }

            AdaptiveStack(alignment: .leading, spacing: 10) {
                Button {
                    Task {
                        withAnimation(.smooth(duration: 0.25)) { message = "" }
                        let reply = await health.connectAll()
                        withAnimation(.smooth(duration: 0.25)) { message = reply }
                        if health.enabled {
                            await health.sync(context: context, days: 90)
                            syncBurst += 1
                        }
                    }
                } label: {
                    Label(health.enabled ? "Update Access" : "Connect Read & Write", systemImage: "heart.text.square.fill")
                        .font(.buttonLabel)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(Color(hex: 0xB31942))
                .disabled(health.syncing)

                Button {
                    Task {
                        await health.sync(context: context, days: 90)
                        withAnimation(.smooth(duration: 0.25)) {
                            message = "Synced \(health.lastReadCount) data point(s) from the last 90 days."
                        }
                        syncBurst += 1
                    }
                } label: {
                    Label(health.syncing ? "Syncing…" : "Sync Now", systemImage: "arrow.clockwise")
                        .font(.buttonLabel)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .disabled(health.syncing || !health.enabled)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xBE123C), Color(hex: 0xE11D48), Color(hex: 0xF97316)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
        .shadow(color: Color(hex: 0xBE123C).opacity(0.28), radius: 16, x: 0, y: 8)
    }

    private func bannerChip(symbol: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption2).accessibilityHidden(true)
            Text(text).font(.badge)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.20), in: .capsule)
    }

    // MARK: - Live Snapshot

    private var todaySnapshot: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("Today on Device", symbol: "waveform.path.ecg", color: .healthAccent)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                spacing: 12
            ) {
                StatCard(title: "Steps", value: formatValue(today?.steps), detail: "Walking & running", symbol: "figure.walk", palette: .mint)
                StatCard(title: "Active Energy", value: formatValue(today?.activeKcal, unit: "kcal"), detail: "Rest \(formatValue(today?.restingKcal, unit: "kcal"))", symbol: "flame.fill", palette: .sunset)
                StatCard(title: "Distance", value: formatValue(today?.distanceKm, unit: "km"), detail: "Covered today", symbol: "figure.run", palette: .ocean)
                StatCard(title: "Sleep", value: formatValue(today?.sleepHours, unit: "h"), detail: "Night ending today", symbol: "bed.double.fill", palette: .lavender)
                StatCard(title: "Heart Rate", value: formatValue(today?.heartRate, unit: "bpm"), detail: "Resting \(formatValue(today?.restingHR, unit: "bpm"))", symbol: "heart.fill", palette: .health)
                StatCard(title: "HRV", value: formatValue(extras.hrvMs, unit: "ms"), detail: "Recovery signal", symbol: "waveform.path", palette: .indigo)
                StatCard(title: "Exercise", value: formatValue(today?.exerciseMin, unit: "min"), detail: "Stand \(formatValue(extras.standMinutes, unit: "min"))", symbol: "timer", palette: .solar)
                StatCard(title: "Flights", value: formatValue(extras.flights), detail: "Water \(formatValue(extras.waterMl, unit: "ml"))", symbol: "stairs", palette: .coral)
            }
        }
    }

    // MARK: - Auto-Write Controls

    private var autoWriteControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("Auto-Write to Apple Health", symbol: "arrow.up.circle.fill", color: .info)
            VStack(spacing: 12) {
                writeToggle("Weight Logs", "Saves each weigh-in as body mass", "scalemass.fill", .indigo, Binding(
                    get: { health.autoWriteWeight }, set: { health.autoWriteWeight = $0 }
                ))
                Divider()
                writeToggle("Body Measurements", "Saves height, body fat, and lean mass", "ruler.fill", .berry, Binding(
                    get: { health.autoWriteMeasurements }, set: { health.autoWriteMeasurements = $0 }
                ))
                Divider()
                writeToggle("Water Intake", "Saves every quick sip and logged drink", "drop.fill", .ocean, Binding(
                    get: { health.autoWriteWater }, set: { health.autoWriteWater = $0 }
                ))
                Divider()
                writeToggle("Meals & Macros", "Saves calories, protein, carbs, and fat", "fork.knife", .coral, Binding(
                    get: { health.autoWriteNutrition }, set: { health.autoWriteNutrition = $0 }
                ))
                Divider()
                writeToggle("Workouts", "Saves sessions, duration, distance, and energy", "figure.run", .sunset, Binding(
                    get: { health.autoWriteWorkouts }, set: { health.autoWriteWorkouts = $0 }
                ))
            }
            .colorfulCard(.neutral)
        }
    }

    private func writeToggle(_ title: String, _ detail: String, _ symbol: String, _ palette: CardPalette, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            AdaptiveStack(alignment: .leading, spacing: 10) {
                if !dynamicTypeSize.isAccessibilitySize {
                    IconTile(systemImage: symbol, color: palette.tileColor, size: 29)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.rowTitle).foregroundStyle(Color.ink)
                    Text(detail).font(.note).foregroundStyle(Color.inkSecondary)
                }
            }
        }
        .tint(Color.healthAccent)
    }

    // MARK: - Write Permissions Status

    private var writePermissionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("Write Permissions", symbol: "checkmark.shield.fill", color: .success)
            VStack(spacing: 10) {
                ForEach(HealthCategory.writableCases) { category in
                    let access = health.writeAccess(for: category)
                    AdaptiveStack(alignment: .leading, spacing: 10) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            IconTile(systemImage: category.symbol, color: category.palette.tileColor, size: 28)
                        }
                        Text(category.rawValue)
                            .font(.rowTitle)
                            .foregroundStyle(Color.ink)
                        Spacer(minLength: 8)
                        StatusPill(text: access.label, symbol: access.symbol, color: access.color)
                    }
                    if category != HealthCategory.writableCases.last {
                        Divider()
                    }
                }
                Button {
                    Task {
                        let reply = await health.requestWriting()
                        withAnimation(.smooth(duration: 0.25)) { message = reply }
                    }
                } label: {
                    Label("Allow All Writes", systemImage: "square.and.arrow.up.fill")
                        .font(.buttonLabel)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .tint(Color.healthAccent)
                .padding(.top, 6)
            }
            .colorfulCard(.neutral)
        }
    }

    // MARK: - Read Categories

    private var readCategoriesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("Read Categories", symbol: "arrow.down.circle.fill", color: .sleepAccent)
            VStack(alignment: .leading, spacing: 12) {
                Text("For privacy, Apple does not tell apps whether read access was granted. If a metric stays empty, open Settings > Health > Data Access > PulseFit.")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)

                AdaptiveStack(alignment: .leading, spacing: 10) {
                    Button {
                        Task {
                            let reply = await health.request(HealthCategory.allCases)
                            withAnimation(.smooth(duration: 0.25)) { message = reply }
                        }
                    } label: {
                        Label("Request All Reads", systemImage: "checklist")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.glassProminent)

                    Button {
                        Task {
                            await health.sync(context: context, days: 365)
                            withAnimation(.smooth(duration: 0.25)) {
                                message = "Full 1-year sync finished (\(health.lastReadCount) point(s))."
                            }
                            syncBurst += 1
                        }
                    } label: {
                        Label("Sync 1 Year", systemImage: "calendar")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.glass)
                    .disabled(health.syncing || !health.enabled)
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2),
                    spacing: 8
                ) {
                    ForEach(HealthCategory.allCases) { category in
                        Button {
                            Task {
                                let reply = await health.request([category])
                                withAnimation(.smooth(duration: 0.25)) { message = "\(category.rawValue): \(reply)" }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                IconTile(systemImage: category.symbol, color: category.palette.tileColor, size: 26)
                                Text(category.rawValue)
                                    .font(.metricCaption)
                                    .foregroundStyle(Color.ink)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .colorfulCard(.neutral)
        }
    }

    // MARK: - Activity Feed

    private var recentActivityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("Recent Read & Write Log", symbol: "clock.arrow.circlepath", color: .info)
            VStack(alignment: .leading, spacing: 10) {
                if health.cache.events.isEmpty {
                    ContentUnavailableView {
                        Label("No Health Activity Yet", systemImage: "heart.text.square")
                    } description: {
                        Text("Connect Apple Health above to start syncing reads and writes.")
                    }
                } else {
                    ForEach(health.cache.events.prefix(12)) { event in
                        AdaptiveStack(alignment: .leading, spacing: 10) {
                            let icon: String = switch event.direction {
                            case .read: "arrow.down.circle.fill"
                            case .write: "arrow.up.circle.fill"
                            case .info: "info.circle.fill"
                            }
                            let tint: Color = switch event.direction {
                            case .read: .info
                            case .write: .success
                            case .info: .healthAccent
                            }
                            Image(systemName: icon)
                                .font(.symbol)
                                .foregroundStyle(tint)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.message)
                                    .font(.rowSubtitle)
                                    .foregroundStyle(Color.ink)
                                Text(event.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                                    .font(.note)
                                    .foregroundStyle(Color.inkSecondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .colorfulCard(.neutral)
        }
    }

    private func formatValue(_ value: Double?, unit: String = "") -> String {
        guard let value, value > 0 else { return "—" }
        return unit.isEmpty ? value.clean : "\(value.clean) \(unit)"
    }
}
