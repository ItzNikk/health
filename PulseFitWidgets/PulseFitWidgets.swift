import SwiftUI
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

private enum WidgetPalette {
    static let canvas = Color(red: 0.04, green: 0.05, blue: 0.08)
    static let surface = Color(red: 0.085, green: 0.095, blue: 0.135)
    static let border = Color(red: 0.16, green: 0.18, blue: 0.24)
    static let secondaryText = Color(red: 0.63, green: 0.67, blue: 0.76)

    static let emerald = Color(red: 0.20, green: 0.83, blue: 0.60)
    static let coral = Color(red: 1.0, green: 0.48, blue: 0.27)
    static let indigo = Color(red: 0.51, green: 0.55, blue: 0.97)
    static let rose = Color(red: 0.98, green: 0.44, blue: 0.52)
    static let amber = Color(red: 0.98, green: 0.75, blue: 0.14)

    static let backgroundGradient = LinearGradient(
        colors: [surface, canvas],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct PulseFitEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct PulseFitTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulseFitEntry {
        PulseFitEntry(
            date: .now,
            snapshot: WidgetSnapshot(
                steps: 6420,
                stepGoal: 8000,
                weightKg: 72.4,
                goalWeightKg: 70.0,
                streakDays: 5,
                weekWorkouts: 2,
                weeklyTarget: 3,
                sleepHours: 7.2,
                restingHR: 58
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (PulseFitEntry) -> Void) {
        completion(PulseFitEntry(date: .now, snapshot: WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseFitEntry>) -> Void) {
        let entry = PulseFitEntry(date: .now, snapshot: WidgetSnapshot.load())
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct DailyProgressWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PulseFitEntry

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: snap.stepProgress) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text("\(Int(snap.stepProgress * 100))%")
                    .font(.caption2.bold())
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("\(Int(snap.steps)) steps", systemImage: "figure.walk")
                    .font(.caption.bold())
                Text("\(snap.weekWorkouts)/\(snap.weeklyTarget) workouts")
                    .font(.caption2)
                if snap.streakDays > 0 {
                    Text("\(snap.streakDays)-day streak")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        case .systemMedium:
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("PulseFit Today", systemImage: "heart.fill")
                        .font(.caption.bold())
                        .foregroundStyle(WidgetPalette.rose)
                    Spacer()
                    if snap.streakDays > 0 {
                        Label("\(snap.streakDays)d streak", systemImage: "flame.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(WidgetPalette.amber)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(WidgetPalette.amber.opacity(0.16), in: Capsule())
                    }
                }
                HStack(spacing: 12) {
                    metricBar("Steps", value: "\(Int(snap.steps))", goal: "\(Int(snap.stepGoal))", progress: snap.stepProgress, color: WidgetPalette.emerald)
                    metricBar("Workouts", value: "\(snap.weekWorkouts)", goal: "\(snap.weeklyTarget)", progress: min(Double(snap.weekWorkouts) / Double(max(snap.weeklyTarget, 1)), 1), color: WidgetPalette.indigo)
                }
            }
            .foregroundStyle(.white)
            .padding(2)
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(WidgetPalette.amber)
                    Text(snap.streakDays > 0 ? "\(snap.streakDays)d" : "Today")
                        .font(.caption.bold())
                    Spacer()
                    Text("\(snap.weekWorkouts)/\(snap.weeklyTarget)")
                        .font(.caption2.bold())
                        .foregroundStyle(WidgetPalette.secondaryText)
                }
                Spacer()
                Text("\(Int(snap.steps))")
                    .font(.title2.bold().monospacedDigit())
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("steps of \(Int(snap.stepGoal))")
                    .font(.caption2)
                    .foregroundStyle(WidgetPalette.secondaryText)
                ProgressView(value: snap.stepProgress)
                    .tint(WidgetPalette.emerald)
                HStack {
                    Text("\(snap.weekWorkouts) workouts")
                        .foregroundStyle(WidgetPalette.indigo)
                    Spacer()
                    Text("\(Int(snap.calories)) kcal")
                        .foregroundStyle(WidgetPalette.coral)
                }
                .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(.white)
        }
    }

    private func metricBar(_ title: String, value: String, goal: String, progress: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(WidgetPalette.secondaryText)
            Text(value)
                .font(.headline.bold().monospacedDigit())
                .foregroundStyle(.white)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            ProgressView(value: progress)
                .tint(color)
            Text("of \(goal)")
                .font(.caption2)
                .foregroundStyle(WidgetPalette.secondaryText)
                .lineLimit(1)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(WidgetPalette.border, lineWidth: 0.5)
        )
    }
}

struct WeightTrainingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PulseFitEntry

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Weight", systemImage: "scalemass.fill")
                        .font(.caption.bold())
                        .foregroundStyle(WidgetPalette.indigo)
                    Spacer(minLength: 2)
                    Text(snap.formattedWeight)
                        .font(.title2.bold().monospacedDigit())
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text(snap.formattedGoalWeight)
                        .font(.caption2)
                        .foregroundStyle(WidgetPalette.secondaryText)
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(WidgetPalette.border, lineWidth: 0.5)
                )

                VStack(alignment: .leading, spacing: 6) {
                    Label("This Week", systemImage: "dumbbell.fill")
                        .font(.caption.bold())
                        .foregroundStyle(WidgetPalette.coral)
                    Spacer(minLength: 2)
                    Text("\(snap.weekWorkouts) / \(snap.weeklyTarget)")
                        .font(.title2.bold().monospacedDigit())
                        .foregroundStyle(.white)
                    ProgressView(value: snap.workoutProgress)
                        .tint(WidgetPalette.coral)
                    if snap.sleepHours > 0 {
                        Text(String(format: "Sleep %.1f h", snap.sleepHours))
                            .font(.caption2)
                            .foregroundStyle(WidgetPalette.secondaryText)
                    } else {
                        Text("Workouts logged")
                            .font(.caption2)
                            .foregroundStyle(WidgetPalette.secondaryText)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(WidgetPalette.border, lineWidth: 0.5)
                )
            }
            .foregroundStyle(.white)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Label("Weight", systemImage: "scalemass.fill")
                    .font(.caption.bold())
                    .foregroundStyle(WidgetPalette.indigo)
                Spacer()
                Text(snap.formattedWeight)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(snap.formattedGoalWeight)
                    .font(.caption2)
                    .foregroundStyle(WidgetPalette.secondaryText)
                Rectangle()
                    .fill(WidgetPalette.border)
                    .frame(height: 0.75)
                    .padding(.vertical, 2)
                HStack(spacing: 5) {
                    Image(systemName: "dumbbell.fill")
                        .foregroundStyle(WidgetPalette.coral)
                    Text("\(snap.weekWorkouts)/\(snap.weeklyTarget) workouts")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                }
            }
            .foregroundStyle(.white)
        }
    }
}

struct DailyProgressWidget: Widget {
    let kind = "DailyProgressWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PulseFitTimelineProvider()) { entry in
            DailyProgressWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetPalette.backgroundGradient
                }
        }
        .configurationDisplayName("Daily Progress")
        .description("Track steps, protein, calories, and your streak at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct WeightTrainingWidget: Widget {
    let kind = "WeightTrainingWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PulseFitTimelineProvider()) { entry in
            WeightTrainingWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetPalette.backgroundGradient
                }
        }
        .configurationDisplayName("Weight & Workouts")
        .description("See your latest weight, goal, and weekly workout progress.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#if canImport(ActivityKit)
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            let range = timerRange(for: context.state)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: "timer")
                                .font(.caption2.bold())
                                .foregroundStyle(WidgetPalette.coral)
                            Text(context.state.endTime > .now && !context.isStale ? "REST" : "WORKOUT")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(WidgetPalette.coral)
                            Text("· \(context.attributes.workoutName)")
                                .font(.caption2)
                                .foregroundStyle(WidgetPalette.secondaryText)
                                .lineLimit(1)
                        }
                        Text(context.state.exerciseName.isEmpty ? "Next Set" : context.state.exerciseName)
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    Spacer()
                    clock(context.state, resting: !context.isStale)
                        .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.trailing)
                }

                ProgressView(timerInterval: range, countsDown: true)
                    .progressViewStyle(.linear)
                    .tint(WidgetPalette.coral)
            }
            .padding(16)
            .activityBackgroundTint(WidgetPalette.canvas)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let range = timerRange(for: context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(context.state.endTime > .now && !context.isStale ? "Rest" : "Workout", systemImage: "timer")
                            .font(.caption2.bold())
                            .foregroundStyle(WidgetPalette.coral)
                        Text(context.state.exerciseName.isEmpty ? "Next Set" : context.state.exerciseName)
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    clock(context.state, resting: !context.isStale)
                        .font(.title2.bold().monospacedDigit())
                        .foregroundStyle(WidgetPalette.coral)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: 64, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(timerInterval: range, countsDown: true)
                            .progressViewStyle(.linear)
                            .tint(WidgetPalette.coral)
                        Text(context.attributes.workoutName)
                            .font(.caption2)
                            .foregroundStyle(WidgetPalette.secondaryText)
                            .lineLimit(1)
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: "timer")
                    .font(.caption.bold())
                    .foregroundStyle(WidgetPalette.coral)
            } compactTrailing: {
                clock(context.state, resting: !context.isStale)
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 44)
                    .minimumScaleFactor(0.75)
            } minimal: {
                Image(systemName: "timer")
                    .font(.caption2.bold())
                    .foregroundStyle(WidgetPalette.coral)
            }
            .keylineTint(WidgetPalette.coral)
        }
    }

    @ViewBuilder private func clock(_ state: RestTimerAttributes.ContentState, resting: Bool) -> some View {
        if resting && state.endTime > .now {
            Text(timerInterval: timerRange(for: state), countsDown: true)
        } else {
            Text(state.startedAt ?? .now, style: .timer)
        }
    }

    private func timerRange(for state: RestTimerAttributes.ContentState) -> ClosedRange<Date> {
        let duration = TimeInterval(max(1, state.totalSeconds))
        let start = state.endTime.addingTimeInterval(-duration)
        return min(start, state.endTime)...max(start, state.endTime)
    }
}
#endif

@main
struct PulseFitWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyProgressWidget()
        WeightTrainingWidget()
        #if canImport(ActivityKit)
        RestTimerLiveActivity()
        #endif
    }
}
