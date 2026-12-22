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

/// Interactive line/area or bar chart with drag-to-inspect callout pill.
struct TrendChart: View {
    let points: [Point]
    var average: [Point] = []
    var goal: Double = 0
    var bars = false
    var color: Color = .success
    @State private var selected: Date?

    private var picked: Point? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        if points.isEmpty {
            ContentUnavailableView("No Data in Range", systemImage: "chart.xyaxis.line", description: Text("Try a wider range or log a new entry."))
                .frame(minHeight: 180)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let picked {
                        StatusPill(
                            text: "\(picked.date.formatted(date: .abbreviated, time: .omitted)): \(picked.value.clean)",
                            symbol: "scope",
                            color: color
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        Label("Drag chart to inspect", systemImage: "hand.draw")
                            .font(.note)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    Spacer()
                }
                .animation(.smooth(duration: 0.18), value: picked?.date)

                chart
                    .chartPlotStyle {
                        $0.background(color.opacity(0.08).gradient)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(points) { point in
                if bars {
                    BarMark(x: .value("Date", point.date, unit: .day), y: .value("Value", point.value))
                        .foregroundStyle(color.gradient)
                        .cornerRadius(6)
                } else {
                    if average.isEmpty {
                        AreaMark(x: .value("Date", point.date), y: .value("Value", point.value))
                            .foregroundStyle(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    }
                    LineMark(x: .value("Date", point.date), y: .value("Value", point.value), series: .value("Series", "Readings"))
                        .foregroundStyle(color.opacity(average.isEmpty ? 1 : 0.42))
                        .lineStyle(StrokeStyle(lineWidth: average.isEmpty ? 2.5 : 1.5, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                        .foregroundStyle(color)
                        .symbolSize(24)
                }
            }
            ForEach(average) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value), series: .value("Series", "7-day average"))
                    .foregroundStyle(CardPalette.sunset.tileColor)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .interpolationMethod(.monotone)
            }
            if goal > 0 {
                RuleMark(y: .value("Goal", goal))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(CardPalette.lavender.tileColor)
            }
            if let picked {
                RuleMark(x: .value("Selected", picked.date))
                    .foregroundStyle(Color.inkSecondary.opacity(0.55))
            }
        }
        .chartYScale(domain: .automatic(includesZero: bars))
        .chartXSelection(value: $selected)
        .frame(height: 220)
        .animation(.smooth(duration: 0.35), value: points)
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
        ScrollView {
            LazyVStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Range", selection: $range) {
                        ForEach(ChartRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Average by", selection: $grouping) {
                        ForEach(["Daily", "Weekly", "Monthly", "Quarterly", "Yearly"], id: \.self) { Text($0) }
                    }
                    .pickerStyle(.menu)
                    TrendChart(
                        points: shown,
                        average: grouping == "Daily" ? Analytics.movingAverage(shown) : [],
                        goal: units.show(kg: profiles.first?.goalWeightKg ?? 0),
                        color: CardPalette.ocean.tileColor
                    )
                }
                .colorfulCard(.ocean)

                if let trend = Analytics.weightTrend(all) {
                    trendSummary(trend)
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading("History", symbol: "clock.fill", color: CardPalette.indigo.tileColor)
                    if entries.isEmpty {
                        ContentUnavailableView("No Weight Entries", systemImage: "scalemass", description: Text("Tap Add to log your first weigh-in."))
                    } else {
                        ForEach(entries.reversed()) { entry in
                            AdaptiveStack(alignment: .leading, spacing: 10) {
                                IconTile(
                                    systemImage: entry.note == "Apple Health" ? "heart.fill" : "scalemass.fill",
                                    color: entry.note == "Apple Health" ? CardPalette.health.tileColor : CardPalette.indigo.tileColor,
                                    size: 28
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(units.weightText(entry.kg)).font(.rowTitle).foregroundStyle(Color.ink)
                                    Text(entry.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                                        .font(.note)
                                        .foregroundStyle(Color.inkSecondary)
                                    if !entry.note.isEmpty {
                                        Text(entry.note).font(.note).foregroundStyle(Color.inkSecondary)
                                    }
                                }
                                Spacer(minLength: 4)
                                Button(role: .destructive) {
                                    context.delete(entry)
                                    try? context.save()
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.symbol)
                                        .frame(width: 44, height: 44)
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(Color.critical)
                                .accessibilityLabel("Delete weight entry")
                            }
                            if entry.id != entries.first?.id { Divider() }
                        }
                    }
                }
                .colorfulCard(.neutral)
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .navigationTitle("Weight")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Weight", systemImage: "plus") { adding = true }
            }
        }
        .sheet(isPresented: $adding) { LogWeightSheet() }
    }

    private func trendSummary(_ trend: WeightTrend) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Trend Summary", symbol: "chart.line.uptrend.xyaxis", color: CardPalette.indigo.accent)
            LabeledContent("7-day average", value: "\(trend.average7.clean) \(units.weight)")
            LabeledContent("Rate (last 4 weeks)", value: trend.weeklyRate.map { "\($0.formatted(.number.precision(.fractionLength(2)))) \(units.weight)/wk" } ?? "Needs 7 days")
            LabeledContent("Average in range", value: "\(Analytics.average(shown.map(\.value)).clean) \(units.weight)")
            if let first = shown.first, let last = shown.last {
                LabeledContent("Change in range", value: "\((last.value - first.value).clean) \(units.weight)")
            }
            LabeledContent("vs 30 days ago", value: comparison(days: 30))
            LabeledContent("vs 1 year ago", value: comparison(days: 365))
            if trend.plateau {
                StatusPill(text: "Plateau: flat for ~3 weeks", symbol: "equal.circle.fill", color: .warning)
            }
        }
        .colorfulCard(.indigo)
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
    @State private var saved = 0

    private var health: HealthService { .shared }
    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var kg: Double { units.kg(value.number ?? 0) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberRow(title: "Weight", text: $value, unit: units.weight)
                    DatePicker("When", selection: $date, in: ...Date.now)
                    TextField("Note (optional)", text: $note)
                } footer: {
                    Text(health.writes && health.autoWriteWeight
                         ? "Also writes this weigh-in to Apple Health on this iPhone."
                         : "Saved privately on this iPhone.")
                }
            }
            .navigationTitle("Log Weight")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(kg < 25 || kg > 400)
                }
            }
            .sensoryFeedback(.success, trigger: saved)
        }
        .presentationDetents([.medium])
    }

    private func save() {
        let entry = WeightEntry(date: date, kg: kg, note: note)
        context.insert(entry)
        try? context.save()
        saved += 1
        let savedKg = kg, when = date
        Task {
            if let uuid = await health.writeWeight(kg: savedKg, date: when) {
                entry.externalID = uuid
                try? context.save()
            }
        }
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
    @State private var saved = 0

    private var health: HealthService { .shared }
    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var name: String { type == "Custom" ? custom.trimmingCharacters(in: .whitespaces) : type }
    private var writesToHealth: Bool {
        health.writes && health.autoWriteMeasurements && (name == "Body fat" || name == "Height" || name == "Muscle mass")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Measurement", selection: $type) {
                        ForEach(Catalog.measurements + ["Custom"], id: \.self) { Text($0) }
                    }
                    if type == "Custom" { TextField("Name (stored as length)", text: $custom) }
                    NumberRow(title: "Value", text: $value, unit: units.unit(for: type))
                    DatePicker("When", selection: $date, in: ...Date.now)
                    TextField("Note (optional)", text: $note)
                } footer: {
                    Text(writesToHealth
                         ? "Also writes \(name.lowercased()) to Apple Health on this iPhone."
                         : "Saved privately on this iPhone.")
                }
            }
            .navigationTitle("Add Measurement")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.isEmpty || (value.number ?? 0) <= 0)
                }
            }
            .sensoryFeedback(.success, trigger: saved)
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let stored = units.store(value.number ?? 0, type: type)
        let entry = MeasurementEntry(date: date, type: name, value: stored, note: note)
        context.insert(entry)
        try? context.save()
        saved += 1
        let kind = name, when = date
        Task {
            if let uuid = await health.writeMeasurement(type: kind, value: stored, date: when) {
                entry.externalID = uuid
                try? context.save()
            }
        }
        dismiss()
    }
}

struct MeasurementsView: View {
    @Environment(\.modelContext) private var context
    @Namespace private var photoZoom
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
        ScrollView {
            LazyVStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Show", selection: $type) { ForEach(types, id: \.self) { Text($0) } }
                        .pickerStyle(.menu)
                    TrendChart(points: selected.map { Point(date: $0.date, value: units.show($0.value, type: type)) }, color: CardPalette.berry.tileColor)
                    if let first = selected.first, let last = selected.last, selected.count > 1 {
                        let diff = units.show(last.value - first.value, type: type)
                        StatusPill(
                            text: "Change: \(diff >= 0 ? "+" : "")\(diff.clean) \(units.unit(for: type))",
                            symbol: diff <= 0 ? "arrow.down.right" : "arrow.up.right",
                            color: CardPalette.berry.accent
                        )
                    }
                }
                .colorfulCard(.berry)

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading("History", symbol: "ruler.fill", color: CardPalette.lavender.tileColor)
                    if selected.isEmpty {
                        Text("Tap Add to record your first \(type.lowercased()) reading.")
                            .font(.cardDetail)
                            .foregroundStyle(Color.inkSecondary)
                    } else {
                        ForEach(selected.reversed()) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(units.show(entry.value, type: type).clean) \(units.unit(for: type))")
                                        .font(.rowTitle)
                                    Text(entry.date, format: .dateTime.month(.abbreviated).day().year())
                                        .font(.note)
                                        .foregroundStyle(Color.inkSecondary)
                                }
                                Spacer()
                                if entry.note == "Apple Health" {
                                    StatusPill(text: "Health", symbol: "heart.fill", color: .healthAccent)
                                }
                                Button(role: .destructive) {
                                    context.delete(entry)
                                    try? context.save()
                                } label: {
                                    Image(systemName: "trash").frame(width: 44, height: 44).contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(Color.critical)
                                .accessibilityLabel("Delete measurement")
                            }
                            if entry.id != selected.first?.id { Divider() }
                        }
                    }
                }
                .colorfulCard(.neutral)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SectionHeading("Progress Photos", symbol: "photo.on.rectangle.angled", color: CardPalette.solar.tileColor)
                        PhotosPicker(selection: $picked, matching: .images) {
                            Label("Add", systemImage: "plus")
                                .font(.cardTitle)
                        }
                        .buttonStyle(.glassProminent)
                    }
                    if photos.isEmpty {
                        Text("Photos stay privately inside PulseFit on this iPhone.")
                            .font(.note)
                            .foregroundStyle(Color.inkSecondary)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                            ForEach(photos) { photo in
                                NavigationLink {
                                    PhotoDetailView(photo: photo)
                                        .navigationTransition(.zoom(sourceID: photo.id, in: photoZoom))
                                } label: {
                                    PhotoThumbnail(photo: photo)
                                        .matchedTransitionSource(id: photo.id, in: photoZoom)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .colorfulCard(.solar)
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .navigationTitle("Measurements")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Measurement", systemImage: "plus") { adding = true }
            }
        }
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

struct PhotoThumbnail: View {
    let photo: ProgressPhoto
    @State private var image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 170)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityLabel("Progress photo")
            } else {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.elevatedSurface)
                    .frame(height: 170)
                    .overlay(ProgressView())
            }
            Text(photo.date, format: .dateTime.month(.abbreviated).day().year())
                .font(.note)
                .foregroundStyle(Color.inkSecondary)
        }
        .task(id: photo.id) {
            image = await UIImage(data: photo.data)?.byPreparingThumbnail(ofSize: CGSize(width: 600, height: 800))
        }
    }
}

struct PhotoDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let photo: ProgressPhoto
    @State private var image: UIImage?
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 16) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding()
                Spacer()
                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        ShareLink(item: Image(uiImage: image), preview: SharePreview("Progress photo", image: Image(uiImage: image))) {
                            Label("Export Photo", systemImage: "square.and.arrow.up")
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.glassProminent)
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete", systemImage: "trash")
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.glass)
                    }
                }
                .padding(.bottom, 24)
            } else {
                ProgressView()
            }
        }
        .pulseScreen()
        .navigationTitle(photo.date.formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this progress photo?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Photo", role: .destructive) {
                context.delete(photo)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("This removes the photo from PulseFit on this iPhone.")
        }
        .task(id: photo.id) {
            image = await UIImage(data: photo.data)?.byPreparingThumbnail(ofSize: CGSize(width: 1400, height: 1800))
        }
    }
}
