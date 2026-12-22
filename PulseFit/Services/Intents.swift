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

struct LastPRIntent: AppIntent {
    static let title: LocalizedStringResource = "Last personal record"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "Exercise", requestValueDialog: "Which exercise?") var exercise: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let context = try Store.shared.get().mainContext
        let units = Units(metric: context.profile().metric)
        let records = Analytics.personalRecords(context.all(Workout.self))
        let query = exercise.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else {
            let message = "Tell me an exercise name to look up your personal record."
            return .result(value: message, dialog: "\(message)")
        }
        let match = records.first { $0.key.lowercased() == query }
            ?? records.sorted { $0.key < $1.key }.first { $0.key.lowercased().contains(query) }
        guard let (name, pr) = match else {
            let message = "I couldn't find any personal record for \(exercise) yet."
            return .result(value: message, dialog: "\(message)")
        }
        let message = "\(name): best weight \(units.weightText(pr.bestWeight)), estimated 1RM \(units.weightText(pr.best1RM))."
        return .result(value: message, dialog: "\(message)")
    }
}

struct ReadinessIntent: AppIntent {
    static let title: LocalizedStringResource = "Check readiness score"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let context = try Store.shared.get().mainContext
        let days = context.all(HealthDay.self).sorted { $0.date > $1.date }
        let latest = days.first
        let sleepHours = latest?.sleepHours ?? 0
        let restingHR = latest?.restingHR ?? 0
        let rhrSamples = Array(days.filter { $0.restingHR > 0 }.prefix(14).map(\.restingHR))
        let baselineRHR = rhrSamples.isEmpty ? 0 : Analytics.average(rhrSamples)
        let hrvMs = HealthService.shared.todayExtras.hrvMs

        guard let score = Analytics.readinessScore(
            sleepHours: sleepHours,
            restingHR: restingHR,
            baselineRHR: baselineRHR,
            hrvMs: hrvMs
        ) else {
            let message = "No recovery data is recorded yet. Sync Apple Health to calculate your readiness score."
            return .result(value: message, dialog: "\(message)")
        }

        var details: [String] = []
        if sleepHours > 0 { details.append("\(sleepHours.clean)h sleep") }
        if restingHR > 0 { details.append("\(restingHR.clean) bpm resting HR") }
        if hrvMs > 0 { details.append("\(hrvMs.clean) ms HRV") }
        let suffix = details.isEmpty ? "" : " Based on \(details.joined(separator: ", "))."
        let message = "Your readiness score is \(score) out of 100.\(suffix)"
        return .result(value: message, dialog: "\(message)")
    }
}

struct PulseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogWeightIntent(), phrases: ["Log my weight in \(.applicationName)"], shortTitle: "Log weight", systemImageName: "scalemass")
        AppShortcut(intent: WeekSummaryIntent(), phrases: ["How was my week in \(.applicationName)"], shortTitle: "My week", systemImageName: "chart.bar")
        AppShortcut(intent: AskCoachIntent(), phrases: ["Ask my coach in \(.applicationName)", "Ask \(.applicationName) a question"], shortTitle: "Ask coach", systemImageName: "sparkles")
        AppShortcut(intent: LastPRIntent(), phrases: ["What is my PR in \(.applicationName)", "Last personal record in \(.applicationName)"], shortTitle: "Last PR", systemImageName: "trophy")
        AppShortcut(intent: ReadinessIntent(), phrases: ["What is my readiness in \(.applicationName)", "Check my recovery in \(.applicationName)"], shortTitle: "Readiness", systemImageName: "bolt.heart")
    }
}
