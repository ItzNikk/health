import SwiftUI
import SwiftData

enum HomeSection: String, CaseIterable, Identifiable {
    case greeting, steps, week, workouts
    var id: String { rawValue }
    var title: String {
        switch self {
        case .greeting: "Greeting"
        case .steps: "Steps"
        case .week: "This week"
        case .workouts: "Workout feed"
        }
    }
    static let key = "homeSections"
    static let standard = "greeting,steps,week,workouts"
    static func list(_ raw: String) -> [HomeSection] { raw.split(separator: ",").compactMap { HomeSection(rawValue: String($0)) } }
}

struct CustomizeHomeView: View {
    @AppStorage(HomeSection.key) private var raw = HomeSection.standard

    var body: some View {
        let shown = HomeSection.list(raw)
        List {
            Section("Shown, drag to reorder") {
                ForEach(shown) { item in
                    Toggle(item.title, isOn: Binding(get: { true }, set: { _ in save(shown.filter { $0 != item }) }))
                }
                .onMove { from, to in
                    var list = shown
                    list.move(fromOffsets: from, toOffset: to)
                    save(list)
                }
            }
            Section("Hidden") {
                ForEach(HomeSection.allCases.filter { !shown.contains($0) }) { item in
                    Toggle(item.title, isOn: Binding(get: { false }, set: { _ in save(shown + [item]) }))
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Customize Home")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func save(_ list: [HomeSection]) { raw = list.map(\.rawValue).joined(separator: ",") }
}

struct StepsCard: View {
    @Query private var profiles: [Profile]
    @Query private var days: [HealthDay]
    private var motion: StepsService { .shared }

    var body: some View {
        let synced = days.first { Calendar.current.isDateInToday($0.date) }?.steps ?? 0
        let steps = max(Double(motion.steps ?? 0), synced)
        let goal = max(profiles.first?.stepGoal ?? 8000, 1)
        let progress = min(steps / goal, 1)
        let estKm = steps * 0.00076
        let estKcal = steps * 0.04

        HStack(spacing: 16) {
            AnimatedRing(
                progress: progress,
                color: Color(hex: 0x34D399),
                secondaryColor: Color(hex: 0x38BDF8),
                tertiaryColor: Color(hex: 0x818CF8),
                lineWidth: 10,
                symbol: "figure.walk"
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("STEPS TODAY")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(Color.inkSecondary)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Int(steps).formatted())
                        .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                        .gradientForeground([Color(hex: 0x34D399), Color(hex: 0x38BDF8)])
                        .contentTransition(.numericText())
                    Text("/ \(Int(goal).formatted())")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.inkSecondary)
                }

                HStack(spacing: 12) {
                    Label(String(format: "%.1f km", estKm), systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    Label("\(Int(estKcal)) kcal", systemImage: "flame.fill")
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.inkSecondary)

                if motion.denied {
                    Text("Allow Motion & Fitness in iOS Settings.")
                        .font(.caption2)
                        .foregroundStyle(Color.warning)
                }
            }
            Spacer(minLength: 0)
        }
        .colorfulCard(.mint, cornerRadius: 22, padding: 16)
        .onAppear { if motion.enabled { motion.start() } }
    }
}

struct WeekCard: View {
    @Query private var profiles: [Profile]
    @Query private var workouts: [Workout]

    var body: some View {
        let week = workouts.filter { $0.date > Date.now.addingTimeInterval(-7 * Analytics.day) }
        let target = max(profiles.first?.workoutsPerWeek ?? 3, 1)
        VStack(alignment: .leading, spacing: 8) {
            Label("This week", systemImage: "calendar").font(.subheadline).foregroundStyle(Color.inkSecondary)
            Text("\(week.count) of \(target) workouts").font(.statNumber)
            ProgressView(value: min(Double(week.count) / Double(target), 1))
        }
        .colorfulCard()
    }
}

/// Unfinished workout, kept observable so the resume bar follows it.
@MainActor @Observable
final class ActiveWorkout {
    static let shared = ActiveWorkout()
    var current = SavedWorkout.load()
}

struct ResumeBar: ViewModifier {
    @State private var open = false
    @State private var confirm = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if let workout = ActiveWorkout.shared.current {
                    HStack(spacing: 12) {
                        Button { open = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "chevron.up")
                                VStack(alignment: .leading) {
                                    HStack(spacing: 6) {
                                        Circle().fill(Color.success).frame(width: 8, height: 8)
                                        Text(workout.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                        Text(workout.started, style: .timer).font(.subheadline.monospacedDigit())
                                    }
                                    Text(workout.exercises.last?.name ?? "No exercise")
                                        .font(.caption).foregroundStyle(Color.inkSecondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(.rect)
                        }
                        Button("Discard", systemImage: "trash", role: .destructive) { confirm = true }
                            .labelStyle(.iconOnly)
                            .foregroundStyle(Color.critical)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                }
            }
            .sheet(isPresented: $open) { WorkoutEditor(routine: nil) }
            .confirmationDialog("Discard this workout?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) { SavedWorkout.clear() }
            }
    }
}
