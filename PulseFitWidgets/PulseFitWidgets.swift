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
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(WidgetPalette.emerald.opacity(0.18), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: snap.stepProgress)
                        .stroke(
                            AngularGradient(
                                colors: [WidgetPalette.emerald, Color(red: 0.22, green: 0.74, blue: 0.97), WidgetPalette.indigo, WidgetPalette.emerald],
                                center: .center,
                                startAngle: .degrees(-90),
                                endAngle: .degrees(270)
                            ),
                            style: StrokeStyle(lineWidth: 9, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Image(systemName: "figure.walk")
                            .font(.caption2.bold())
                            .foregroundStyle(WidgetPalette.emerald)
                        Text("\(Int(snap.stepProgress * 100))%")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("STEPS TODAY")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(WidgetPalette.secondaryText)
                        Spacer()
                        if snap.streakDays > 0 {
                            Label("\(snap.streakDays)d", systemImage: "flame.fill")
                                .font(.caption2.bold())
                                .foregroundStyle(WidgetPalette.amber)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(WidgetPalette.amber.opacity(0.16), in: Capsule())
                        }
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Int(snap.steps).formatted())
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [WidgetPalette.emerald, Color(red: 0.22, green: 0.74, blue: 0.97)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        Text("/ \(Int(snap.stepGoal).formatted())")
                            .font(.caption2)
                            .foregroundStyle(WidgetPalette.secondaryText)
                    }

                    HStack(spacing: 10) {
                        Label(String(format: "%.1f km", snap.steps * 0.00076), systemImage: "map.fill")
                        Label("\(snap.weekWorkouts)/\(snap.weeklyTarget) wkts", systemImage: "dumbbell.fill")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WidgetPalette.secondaryText)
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
    private func activityStyle(isResting: Bool, workoutName: String, exerciseName: String) -> (icon: String, accent: Color, secondary: Color, tag: String) {
        if isResting {
            return ("timer", WidgetPalette.coral, WidgetPalette.amber, "REST BREAK")
        }
        let text = (exerciseName + " " + workoutName).lowercased()
        if text.contains("run") || text.contains("jog") || text.contains("sprint") || text.contains("cardio") {
            return ("figure.run", WidgetPalette.emerald, Color(red: 0.22, green: 0.74, blue: 0.97), "CARDIO")
        } else if text.contains("bike") || text.contains("cycle") || text.contains("spin") {
            return ("bicycle", Color(red: 0.22, green: 0.74, blue: 0.97), WidgetPalette.indigo, "CYCLING")
        } else if text.contains("yoga") || text.contains("stretch") || text.contains("mobility") {
            return ("figure.mind.and.body", Color(red: 0.65, green: 0.55, blue: 0.98), WidgetPalette.rose, "MOBILITY")
        } else if text.contains("leg") || text.contains("squat") || text.contains("lunge") || text.contains("calf") || text.contains("quad") || text.contains("hamstring") || text.contains("glute") {
            return ("figure.walk", WidgetPalette.amber, WidgetPalette.coral, "LEG DAY")
        } else if text.contains("pull") || text.contains("row") || text.contains("lat") || text.contains("back") || text.contains("deadlift") {
            return ("figure.rowing", Color(red: 0.22, green: 0.74, blue: 0.97), WidgetPalette.indigo, "PULL DAY")
        } else if text.contains("push") || text.contains("chest") || text.contains("bench") || text.contains("press") || text.contains("dip") {
            return ("figure.strengthtraining.traditional", WidgetPalette.rose, WidgetPalette.coral, "PUSH DAY")
        } else if text.contains("core") || text.contains("ab") || text.contains("plank") || text.contains("crunch") {
            return ("figure.core.training", Color(red: 0.65, green: 0.55, blue: 0.98), WidgetPalette.emerald, "CORE")
        } else if text.contains("arm") || text.contains("curl") || text.contains("bicep") || text.contains("tricep") {
            return ("dumbbell.fill", WidgetPalette.indigo, WidgetPalette.rose, "ARMS")
        }
        return ("figure.strengthtraining.traditional", WidgetPalette.emerald, WidgetPalette.indigo, "LIVE SESSION")
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            let isResting = context.state.endTime > .now && !context.isStale
            let range = timerRange(for: context.state)
            let style = activityStyle(isResting: isResting, workoutName: context.attributes.workoutName, exerciseName: context.state.exerciseName)
            let accent = style.accent
            let badgeIcon = style.icon
            let secondaryColor = style.secondary

            ZStack {
                LinearGradient(
                    colors: isResting
                        ? [Color(red: 0.14, green: 0.08, blue: 0.07), WidgetPalette.canvas]
                        : [Color(red: 0.05, green: 0.12, blue: 0.11), WidgetPalette.canvas],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [accent, secondaryColor],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 44, height: 44)
                            Image(systemName: badgeIcon)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                HStack(spacing: 4) {
                                    Image(systemName: isResting ? "flame.fill" : "bolt.fill")
                                        .font(.system(size: 9, weight: .bold))
                                    Text(style.tag)
                                        .font(.system(size: 9, weight: .heavy))
                                        .tracking(0.8)
                                }
                                .foregroundStyle(accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(accent.opacity(0.18), in: Capsule())

                                Text(context.attributes.workoutName)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(WidgetPalette.secondaryText)
                                    .lineLimit(1)
                            }

                            Text(context.state.exerciseName.isEmpty ? "Next Set Ready" : context.state.exerciseName)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        VStack(alignment: .trailing, spacing: 1) {
                            clock(context.state, resting: !context.isStale)
                                .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.trailing)
                            Text(isResting ? "remaining" : "elapsed")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(WidgetPalette.secondaryText)
                        }
                    }

                    if isResting {
                        ProgressView(timerInterval: range, countsDown: true)
                            .progressViewStyle(.linear)
                            .tint(
                                LinearGradient(
                                    colors: [accent, secondaryColor],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    } else {
                        HStack(spacing: 8) {
                            Label("Stay locked in", systemImage: "sparkles")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                            Spacer()
                            Label("PulseFit", systemImage: "heart.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(WidgetPalette.secondaryText)
                        }
                    }
                }
                .padding(16)
            }
            .activityBackgroundTint(WidgetPalette.canvas)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let isResting = context.state.endTime > .now && !context.isStale
            let range = timerRange(for: context.state)
            let style = activityStyle(isResting: isResting, workoutName: context.attributes.workoutName, exerciseName: context.state.exerciseName)
            let accent = style.accent
            let badgeIcon = style.icon

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(accent.opacity(0.22))
                                .frame(width: 32, height: 32)
                            Image(systemName: badgeIcon)
                                .font(.subheadline.bold())
                                .foregroundStyle(accent)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(isResting ? "REST" : "ACTIVE")
                                .font(.system(size: 9, weight: .heavy))
                                .tracking(0.6)
                                .foregroundStyle(accent)
                            Text(context.state.exerciseName.isEmpty ? "Next Set" : context.state.exerciseName)
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    clock(context.state, resting: !context.isStale)
                        .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: 64, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        if isResting {
                            ProgressView(timerInterval: range, countsDown: true)
                                .progressViewStyle(.linear)
                                .tint(accent)
                        }
                        HStack(spacing: 6) {
                            Label(context.attributes.workoutName, systemImage: "dumbbell.fill")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(WidgetPalette.secondaryText)
                                .lineLimit(1)
                            Spacer()
                            Label(isResting ? "Breathe & recover" : "Strong work", systemImage: isResting ? "wind" : "flame.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(accent)
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: badgeIcon)
                    .font(.caption.bold())
                    .foregroundStyle(accent)
            } compactTrailing: {
                clock(context.state, resting: !context.isStale)
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 44)
                    .minimumScaleFactor(0.75)
            } minimal: {
                Image(systemName: isResting ? "timer" : "flame.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(accent)
            }
            .keylineTint(accent)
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
