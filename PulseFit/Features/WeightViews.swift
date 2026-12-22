import SwiftUI
import SwiftData
import Charts
import PhotosUI

enum ChartRange: String, CaseIterable, Identifiable {
    case month = "1M", quarter = "3M", half = "6M", year = "1Y", all = "All"
    var id: String { rawValue }
    var start: Date {
        let days: Double = switch self {
        case .month: 31
        case .quarter: 92
        case .half: 183
        case .year: 366
        case .all: 36_500
        }
        return Date.now.addingTimeInterval(-days * Analytics.day)
    }
}

/// Line chart with drag-to-inspect. Shared by weight, measurements and insights.
struct TrendChart: View {
    let points: [Point]
    var average: [Point] = []
    var goal: Double = 0
    var bars = false
    var color: Color = Theme.green
    @State private var selected: Date?

    init(points: [Point], average: [Point] = [], goal: Double = 0, bars: Bool = false, color: Color = Theme.green) {
        self.points = points
        self.average = average
        self.goal = goal
        self.bars = bars
        self.color = color
    }

    private var picked: Point? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        if points.isEmpty {
            ContentUnavailableView("No data in this range", systemImage: "chart.xyaxis.line").frame(height: 180)
        } else {
            VStack(alignment: .leading) {
                Text(picked.map { "\($0.date.formatted(date: .abbreviated, time: .omitted)): \($0.value.clean)" } ?? "Drag to inspect")
                    .font(.caption.monospacedDigit()).foregroundStyle(Theme.secondary)
                chart
                    .chartPlotStyle { $0.background(color.opacity(0.08).gradient).clipShape(.rect(cornerRadius: 12)) }
                    .animation(.smooth, value: points.map(\.value))
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(points) { point in
                if bars {
                    BarMark(x: .value("Date", point.date, unit: .day), y: .value("Value", point.value))
                        .foregroundStyle(color.gradient)
                } else {
                    LineMark(x: .value("Date", point.date), y: .value("Value", point.value), series: .value("Series", "Readings"))
                        .foregroundStyle(color.opacity(average.isEmpty ? 1 : 0.4))
                    PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                        .foregroundStyle(color).symbolSize(18)
                }
            }
            ForEach(average) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value), series: .value("Series", "7-day average"))
                    .foregroundStyle(Theme.warm).lineStyle(StrokeStyle(lineWidth: 3))
                    .interpolationMethod(.monotone)
            }
            if goal > 0 {
                RuleMark(y: .value("Goal", goal)).lineStyle(StrokeStyle(lineWidth: 1, dash: [5])).foregroundStyle(Theme.violet)
            }
            if let picked {
                RuleMark(x: .value("Selected", picked.date)).foregroundStyle(Theme.secondary.opacity(0.5))
            }
        }
        .chartYScale(domain: .automatic(includesZero: bars))
        .chartXSelection(value: $selected)
        .frame(height: 220)
        .animation(.smooth, value: points)
    }
}

struct WeightView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date) private var entries: [WeightEntry]
    @State private var range = ChartRange.quarter
    @State private var grouping = "Daily"
    @State private var adding = false

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var all: [Point] { entries.map { Point(date: $0.date, value: units.show(kg: $0.kg)) } }

    private var shown: [Point] {
        let inRange = all.filter { $0.date >= range.start }
        return switch grouping {
        case "Weekly": Analytics.bucket(inRange, by: .weekOfYear)
        case "Monthly": Analytics.bucket(inRange, by: .month)
        case "Quarterly": Analytics.bucket(inRange, by: .quarter)
        case "Yearly": Analytics.bucket(inRange, by: .year)
        default: Analytics.dailyAverages(inRange)
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Range", selection: $range) { ForEach(ChartRange.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                Picker("Average by", selection: $grouping) { ForEach(["Daily", "Weekly", "Monthly", "Quarterly", "Yearly"], id: \.self) { Text($0) } }
                TrendChart(points: shown, average: grouping == "Daily" ? Analytics.movingAverage(shown) : [],
                           goal: units.show(kg: profiles.first?.goalWeightKg ?? 0))
            }
            statistics
            Section("History") {
                if entries.isEmpty { Text("No entries yet. Tap + to add your first weight.") }
                ForEach(entries.reversed()) { entry in
                    VStack(alignment: .leading) {
                        HStack {
                            Text(units.weightText(entry.kg)).font(.headline.monospacedDigit())
                            Spacer()
                            Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                        }
                        if !entry.note.isEmpty { Text(entry.note).font(.caption).foregroundStyle(.secondary) }
                    }
                    .swipeActions { Button("Delete", role: .destructive) { context.delete(entry) } }
                }
            }
        }
        .screenStyle()
        .navigationTitle("Weight")
        .toolbar { Button("Add", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { LogWeightSheet() }
    }

    @ViewBuilder private var statistics: some View {
        if let trend = Analytics.weightTrend(all) {
            Section("Trend") {
                LabeledContent("7-day average", value: "\(trend.average7.clean) \(units.weight)")
                LabeledContent("Rate (last 4 weeks)", value: trend.weeklyRate.map { "\($0.formatted(.number.precision(.fractionLength(2)))) \(units.weight)/week" } ?? "Needs a week of data")
                LabeledContent("Average in range", value: "\(Analytics.average(shown.map(\.value)).clean) \(units.weight)")
                if let first = shown.first, let last = shown.last {
                    LabeledContent("Change in range", value: "\((last.value - first.value).clean) \(units.weight)")
                }
                LabeledContent("Change vs 30 days ago", value: comparison(days: 30))
                LabeledContent("Change vs 1 year ago", value: comparison(days: 365))
                if trend.plateau { Label("Plateau: your weight has been flat for about three weeks.", systemImage: "equal.circle") }
            }
        }
    }

    private func comparison(days: Double) -> String {
        let daily = Analytics.dailyAverages(all)
        let cutoff = Date.now.addingTimeInterval(-days * Analytics.day)
        guard let now = daily.last, let then = daily.last(where: { $0.date <= cutoff }) else { return "Not enough history" }
        return "\((now.value - then.value).clean) \(units.weight)"
    }
}

struct LogWeightSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @State private var value = ""
    @State private var note = ""
    @State private var date = Date.now

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var kg: Double { units.kg(value.number ?? 0) }

    var body: some View {
        NavigationStack {
            Form {
                NumberRow(title: "Weight", text: $value, unit: units.weight)
                DatePicker("When", selection: $date, in: ...Date.now)
                TextField("Note (optional)", text: $note)
            }
            .navigationTitle("Log weight")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(kg < 25 || kg > 400) }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        context.insert(WeightEntry(date: date, kg: kg, note: note))
        try? context.save()
        let saved = kg, when = date
        Task { await HealthService.shared.writeWeight(kg: saved, date: when) }
        GoalEngine.evaluate(context: context)
        dismiss()
    }
}

struct LogMeasurementSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @State private var type = "Waist"
    @State private var custom = ""
    @State private var value = ""
    @State private var note = ""
    @State private var date = Date.now

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var name: String { type == "Custom" ? custom.trimmingCharacters(in: .whitespaces) : type }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Measurement", selection: $type) { ForEach(Catalog.measurements + ["Custom"], id: \.self) { Text($0) } }
                if type == "Custom" { TextField("Name (stored as a length)", text: $custom) }
                NumberRow(title: "Value", text: $value, unit: units.unit(for: type))
                DatePicker("When", selection: $date, in: ...Date.now)
                TextField("Note (optional)", text: $note)
            }
            .navigationTitle("Add measurement")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        context.insert(MeasurementEntry(date: date, type: name, value: units.store(value.number ?? 0, type: type), note: note))
                        try? context.save()
                        dismiss()
                    }
                    .disabled(name.isEmpty || (value.number ?? 0) <= 0)
                }
            }
        }
    }
}

struct MeasurementsView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \MeasurementEntry.date) private var entries: [MeasurementEntry]
    @Query(sort: \ProgressPhoto.date, order: .reverse) private var photos: [ProgressPhoto]
    @State private var type = "Waist"
    @State private var adding = false
    @State private var picked: PhotosPickerItem?

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var types: [String] { Array(Set(entries.map(\.type) + ["Waist"])).sorted() }
    private var selected: [MeasurementEntry] { entries.filter { $0.type == type } }

    var body: some View {
        List {
            Section {
                Picker("Show", selection: $type) { ForEach(types, id: \.self) { Text($0) } }
                TrendChart(points: selected.map { Point(date: $0.date, value: units.show($0.value, type: type)) }, color: Theme.violet)
                if let first = selected.first, let last = selected.last, selected.count > 1 {
                    LabeledContent("Change since first", value: "\(units.show(last.value - first.value, type: type).clean) \(units.unit(for: type))")
                }
            }
            Section("History") {
                ForEach(selected.reversed()) { entry in
                    LabeledContent(entry.date.formatted(date: .abbreviated, time: .omitted),
                                   value: "\(units.show(entry.value, type: type).clean) \(units.unit(for: type))")
                        .swipeActions { Button("Delete", role: .destructive) { context.delete(entry) } }
                }
            }
            Section("Progress photos") {
                PhotosPicker("Add photo", selection: $picked, matching: .images)
                ForEach(photos) { photo in PhotoRow(photo: photo) }
            }
        }
        .screenStyle()
        .navigationTitle("Measurements")
        .toolbar { Button("Add", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { LogMeasurementSheet() }
        .onChange(of: picked) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) {
                    context.insert(ProgressPhoto(data: data))
                    try? context.save()
                }
                picked = nil
            }
        }
    }
}

struct PhotoRow: View {
    @Environment(\.modelContext) private var context
    let photo: ProgressPhoto
    @State private var image: UIImage?

    var body: some View {
        VStack(alignment: .leading) {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 280).clipShape(.rect(cornerRadius: 16))
                    .accessibilityLabel("Progress photo")
                HStack {
                    Text(photo.date.formatted(date: .abbreviated, time: .omitted))
                    Spacer()
                    ShareLink("Export", item: Image(uiImage: image), preview: SharePreview("Progress photo", image: Image(uiImage: image)))
                }
            } else {
                ProgressView()
            }
        }
        .task { image = await UIImage(data: photo.data)?.byPreparingThumbnail(ofSize: CGSize(width: 900, height: 1200)) }
        .swipeActions { Button("Delete", role: .destructive) { context.delete(photo) } }
    }
}
