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
        VStack(alignment: .leading, spacing: 8) {
            Label("Steps today", systemImage: "figure.walk").font(.subheadline).foregroundStyle(Color.inkSecondary)
            HStack(alignment: .firstTextBaseline) {
                Text(Int(steps).formatted()).font(.heroNumber)
                Text("/ \(Int(goal).formatted())").foregroundStyle(Color.inkSecondary)
            }
            ProgressView(value: min(steps / goal, 1))
            if !motion.enabled {
                Button("Allow Step Tracking") { motion.start() }.buttonStyle(.borderedProminent)
            } else if motion.denied {
                Text("Allow Motion & Fitness for PulseFit in iOS Settings.").font(.footnote).foregroundStyle(Color.inkSecondary)
            }
        }
        .colorfulCard()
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

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if let workout = ActiveWorkout.shared.current {
                    Button { open = true } label: {
                        HStack {
                            Image(systemName: "chevron.up")
                            VStack(alignment: .leading) {
                                Text(workout.name).font(.subheadline.weight(.semibold))
                                Text("Workout in progress").font(.caption).foregroundStyle(Color.inkSecondary)
                            }
                            Spacer()
                            Text(workout.started, style: .timer).monospacedDigit().multilineTextAlignment(.trailing)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .sheet(isPresented: $open) { WorkoutEditor(routine: nil) }
    }
}
