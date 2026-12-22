import SwiftUI
import WidgetKit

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
                calories: 1650,
                calorieGoal: 2200,
                protein: 98,
                proteinGoal: 120,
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
                Text("\(Int(snap.calories)) kcal · \(Int(snap.protein))g protein")
                    .font(.caption2)
                if snap.streakDays > 0 {
                    Text("\(snap.streakDays)-day streak")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        case .systemMedium:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("PulseFit Today", systemImage: "heart.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.pink)
                    Spacer()
                    if snap.streakDays > 0 {
                        Label("\(snap.streakDays)d streak", systemImage: "flame.fill")
                            .font(.caption2.bold())
                            .foregroundStyle(.orange)
                    }
                }
                HStack(spacing: 12) {
                    metricBar("Steps", value: "\(Int(snap.steps))", goal: "\(Int(snap.stepGoal))", progress: snap.stepProgress, color: .green)
                    metricBar("Protein", value: "\(Int(snap.protein))g", goal: "\(Int(snap.proteinGoal))g", progress: snap.proteinProgress, color: .indigo)
                    metricBar("Calories", value: "\(Int(snap.calories))", goal: "\(Int(snap.calorieGoal))", progress: snap.calorieProgress, color: .orange)
                }
            }
            .padding(2)
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(.orange)
                    Text(snap.streakDays > 0 ? "\(snap.streakDays)d" : "Today")
                        .font(.caption.bold())
                    Spacer()
                    Text("\(snap.weekWorkouts)/\(snap.weeklyTarget)")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(Int(snap.steps))")
                    .font(.title2.bold().monospacedDigit())
                    .minimumScaleFactor(0.7)
                Text("steps of \(Int(snap.stepGoal))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                ProgressView(value: snap.stepProgress)
                    .tint(.green)
                HStack {
                    Text("\(Int(snap.protein))g P")
                    Spacer()
                    Text("\(Int(snap.calories)) kcal")
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            }
        }
    }

    private func metricBar(_ title: String, value: String, goal: String, progress: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.bold().monospacedDigit())
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            ProgressView(value: progress)
                .tint(color)
            Text("of \(goal)")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WeightTrainingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PulseFitEntry

    private var snap: WidgetSnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Weight", systemImage: "scalemass.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.indigo)
                    Text(snap.formattedWeight)
                        .font(.title2.bold().monospacedDigit())
                        .minimumScaleFactor(0.75)
                    Text(snap.formattedGoalWeight)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Label("This Week", systemImage: "dumbbell.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                    Text("\(snap.weekWorkouts) / \(snap.weeklyTarget)")
                        .font(.title2.bold().monospacedDigit())
                    ProgressView(value: snap.workoutProgress)
                        .tint(.orange)
                    if snap.sleepHours > 0 {
                        Text(String(format: "Sleep %.1f h", snap.sleepHours))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Workouts logged")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(2)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Label("Weight", systemImage: "scalemass.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.indigo)
                Spacer()
                Text(snap.formattedWeight)
                    .font(.title2.bold().monospacedDigit())
                    .minimumScaleFactor(0.7)
                Text(snap.formattedGoalWeight)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Divider()
                HStack {
                    Image(systemName: "dumbbell.fill")
                        .foregroundStyle(.orange)
                    Text("\(snap.weekWorkouts)/\(snap.weeklyTarget) workouts")
                        .font(.caption2.bold())
                }
            }
        }
    }
}

struct DailyProgressWidget: Widget {
    let kind = "DailyProgressWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PulseFitTimelineProvider()) { entry in
            DailyProgressWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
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
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Weight & Workouts")
        .description("See your latest weight, goal, and weekly workout progress.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct PulseFitWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyProgressWidget()
        WeightTrainingWidget()
    }
}
