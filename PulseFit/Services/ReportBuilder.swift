import SwiftUI
import SwiftData
import Charts
import UIKit

@MainActor
enum ReportBuilder {
    nonisolated private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)

    static func build(context: ModelContext, from: Date, to: Date, observations: String) -> (pdf: Data, summary: String) {
        let profile = context.profile()
        let units = Units(metric: profile.metric)
        let inRange = { (d: Date) in d >= from && d <= to }
        let weights = context.all(WeightEntry.self).filter { inRange($0.date) }.sorted { $0.date < $1.date }
        let workouts = context.all(Workout.self).filter { inRange($0.date) }
        let health = context.all(HealthDay.self).filter { inRange($0.date) }
        let measures = Dictionary(grouping: context.all(MeasurementEntry.self).filter { inRange($0.date) }, by: \.type)
        let minutes = workouts.reduce(0) { $0 + $1.minutes }
        let volume = workouts.reduce(0) { $0 + Analytics.volume($1.exercises) }
        let change = (weights.last?.kg ?? 0) - (weights.first?.kg ?? 0)
        let summary = "\(workouts.count) workouts, \(minutes.clean) min, weight change \(weights.count > 1 ? units.weightText(change) : "not available")"

        var sections: [(String, [String])] = []
        sections.append(("Profile", ["\(profile.name) · \(profile.focus) · height \(units.show(cm: profile.heightCm).clean) \(units.length)"]))
        sections.append(("Weight", weights.isEmpty ? ["No weight entries in this period."] : [
            "Start \(units.weightText(weights.first?.kg ?? 0)), end \(units.weightText(weights.last?.kg ?? 0))",
            "Average \(units.weightText(Analytics.average(weights.map(\.kg))))"]))
        sections.append(("Measurements", measures.isEmpty ? ["None recorded."] : measures.keys.sorted().map { type in
            let list = (measures[type] ?? []).sorted { $0.date < $1.date }
            return "\(type): \(units.show(list.first?.value ?? 0, type: type).clean) to \(units.show(list.last?.value ?? 0, type: type).clean) \(units.unit(for: type))"
        }))
        sections.append(("Workouts", ["\(workouts.count) sessions, \(minutes.clean) minutes, volume \(units.weightText(volume))"]))
        let stepDays = health.filter { $0.steps > 0 }
        let sleepDays = health.filter { $0.sleepHours > 0 }
        sections.append(("Activity", [
            stepDays.isEmpty ? "No step data." : "Average steps \(Analytics.average(stepDays.map(\.steps)).rounded().clean) (\(stepDays.count) days)",
            sleepDays.isEmpty ? "No sleep data." : "Average sleep \(Analytics.average(sleepDays.map(\.sleepHours)).clean) h (\(sleepDays.count) nights)"]))
        var records: [String: Double] = [:]
        for e in workouts.flatMap(\.exercises) {
            for s in e.sets where s.done { records[e.name] = max(records[e.name] ?? 0, s.kg) }
        }
        sections.append(("Heaviest lifts in period", records.isEmpty ? ["None."] : records.keys.sorted().map { "\($0): \(units.weightText(records[$0] ?? 0))" }))
        let goals = context.all(Goal.self)
        sections.append(("Goals", goals.isEmpty ? ["No goals set."] : goals.map { "\($0.title): \(Int(min(GoalEngine.progress($0, context: context), 1) * 100))% (current)" }))
        if !observations.isEmpty { sections.append(("AI observations (generated, check against your data)", observations.components(separatedBy: "\n"))) }

        let points = weights.map { Point(date: $0.date, value: units.show(kg: $0.kg)) }
        let chart = ImageRenderer(content: Chart(points) { point in
            LineMark(x: .value("Date", point.date), y: .value("Weight", point.value))
            PointMark(x: .value("Date", point.date), y: .value("Weight", point.value))
        }.chartYScale(domain: .automatic(includesZero: false)).frame(width: 500, height: 200).padding(8).background(.white).environment(\.colorScheme, .light))
        chart.scale = 2
        let image = points.count > 1 ? chart.uiImage : nil

        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let pdf = renderer.pdfData { ctx in
            ctx.beginPage()
            var y: CGFloat = 40
            func draw(_ text: String, _ font: UIFont, _ color: UIColor = .black) {
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let string = NSAttributedString(string: text, attributes: attributes)
                let height = ceil(string.boundingRect(with: CGSize(width: 515, height: 700), options: .usesLineFragmentOrigin, context: nil).height)
                if y + height > page.height - 40 { ctx.beginPage(); y = 40 }
                string.draw(with: CGRect(x: 40, y: y, width: 515, height: height), options: .usesLineFragmentOrigin, context: nil)
                y += height + 6
            }
            draw("PulseFit report", .boldSystemFont(ofSize: 24), UIColor(red: 0.07, green: 0.39, blue: 0.31, alpha: 1))
            draw("\(from.formatted(date: .long, time: .omitted)) to \(to.formatted(date: .long, time: .omitted))", .systemFont(ofSize: 12), .darkGray)
            for (title, lines) in sections {
                y += 8
                draw(title, .boldSystemFont(ofSize: 15))
                for line in lines where !line.isEmpty { draw(line, .systemFont(ofSize: 11)) }
                if title == "Weight", let image {
                    if y + 216 > page.height - 40 { ctx.beginPage(); y = 40 }
                    image.draw(in: CGRect(x: 40, y: y, width: 516, height: 216))
                    y += 224
                }
            }
        }
        return (pdf, summary)
    }
}
