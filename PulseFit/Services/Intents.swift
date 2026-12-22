import AppIntents
import SwiftData

/// Siri, Shortcuts, Spotlight, and Action button. No Siri entitlement is needed.
struct LogWeightIntent: AppIntent {
    static let title: LocalizedStringResource = "Log weight"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "Weight in your app units") var weight: Double

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = try Store.shared.get().mainContext
        let units = Units(metric: context.profile().metric)
        let kg = units.kg(weight)
        guard kg > 25, kg < 400 else {
            return .result(dialog: "That weight looks out of range, so I didn't save it.")
        }
        let entry = WeightEntry(kg: kg, note: "Siri")
        context.insert(entry)
        try context.save()
        if let uuid = await HealthService.shared.writeWeight(kg: kg, date: entry.date) {
            entry.externalID = uuid
            try? context.save()
            return .result(dialog: "Saved \(weight.clean) \(units.weight) and synced to Apple Health.")
        }
        return .result(dialog: "Saved \(weight.clean) \(units.weight).")
    }
}

struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log water"
    @Parameter(title: "Millilitres", default: 250) var millilitres: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard millilitres > 0, millilitres <= 3000 else {
            return .result(dialog: "Choose between 1 and 3000 millilitres.")
        }
        let context = try Store.shared.get().mainContext
        let entry = WaterEntry(ml: Double(millilitres))
        context.insert(entry)
        try context.save()
        await HealthService.shared.writeWater(ml: Double(millilitres), date: entry.date)
        return .result(dialog: "Added \(millilitres) millilitres of water.")
    }
}

struct WeekSummaryIntent: AppIntent {
    static let title: LocalizedStringResource = "Weekly fitness summary"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = try Store.shared.get().mainContext
        let since = Date.now.addingTimeInterval(-7 * Analytics.day)
        let week = context.all(Workout.self).filter { $0.date > since }
        let minutes = week.reduce(0) { $0 + $1.minutes }
        return .result(dialog: "In the last 7 days you logged \(week.count) workouts and \(minutes.clean) minutes.")
    }
}

struct AskCoachIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask my fitness coach"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "Question", requestValueDialog: "What do you want to ask?") var question: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let context = try Store.shared.get().mainContext
        let answer = try await CoachService.reply(to: question, history: [], context: context).text
        return .result(value: answer, dialog: "\(answer)")
    }
}

struct PulseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogWeightIntent(), phrases: ["Log my weight in \(.applicationName)"], shortTitle: "Log weight", systemImageName: "scalemass")
        AppShortcut(intent: LogWaterIntent(), phrases: ["Log water in \(.applicationName)"], shortTitle: "Log water", systemImageName: "drop")
        AppShortcut(intent: WeekSummaryIntent(), phrases: ["How was my week in \(.applicationName)"], shortTitle: "My week", systemImageName: "chart.bar")
        AppShortcut(intent: AskCoachIntent(), phrases: ["Ask my coach in \(.applicationName)", "Ask \(.applicationName) a question"], shortTitle: "Ask coach", systemImageName: "sparkles")
    }
}
