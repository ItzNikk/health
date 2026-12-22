import SwiftUI
import SwiftData
import PDFKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var profiles: [Profile]
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("accent") private var accent = AccentChoice.coral.rawValue
    @AppStorage("faceLock") private var faceLock = false

    private var health: HealthService { .shared }
    private var selectedAccent: AccentChoice {
        if accent == "orange" { return .coral }
        return AccentChoice(rawValue: accent) ?? .coral
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Accent Color").font(.rowTitle)
                        HStack(spacing: 12) {
                            ForEach(AccentChoice.allCases) { choice in
                                let isSelected = choice == selectedAccent
                                Button {
                                    accent = choice.rawValue
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(choice.color.gradient)
                                            .frame(width: 34, height: 34)
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .frame(width: 44, height: 44)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 2)
                                            .padding(2)
                                    )
                                    .contentShape(.circle)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(choice.label)
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            }
                        }
                    }
                    .sensoryFeedback(.selection, trigger: accent)
                }

                if let profile = profiles.first {
                    TargetsSection(profile: profile)
                }

                Section("Connections & Tools") {
                    NavigationLink {
                        HealthHubView()
                    } label: {
                        HStack(spacing: 12) {
                            if !dynamicTypeSize.isAccessibilitySize {
                                IconTile(systemImage: "heart.fill", color: CardPalette.health.tileColor, size: 29)
                            }
                            Text("Apple Health").font(.rowTitle)
                            Spacer()
                            StatusPill(
                                text: health.enabled ? "On" : "Off",
                                symbol: health.enabled ? "checkmark.circle.fill" : "circle.dashed",
                                color: health.enabled ? .success : .inkSecondary
                            )
                        }
                    }
                    NavigationLink {
                        GoogleHealthSettings()
                    } label: {
                        settingsRow("Google Health", "waveform.path.ecg", CardPalette.ocean.tileColor)
                    }
                    NavigationLink {
                        ReminderSettings()
                    } label: {
                        settingsRow("Reminders", "bell.badge.fill", CardPalette.sunset.tileColor)
                    }
                    NavigationLink {
                        ReportsView()
                    } label: {
                        settingsRow("PDF Reports", "doc.richtext.fill", CardPalette.lavender.tileColor)
                    }
                    NavigationLink {
                        DataView()
                    } label: {
                        settingsRow("Data Management", "externaldrive.fill", CardPalette.mint.tileColor)
                    }
                }

                Section("Privacy") {
                    Toggle(isOn: $faceLock) {
                        settingsRow("Lock with Face ID", "faceid", CardPalette.indigo.tileColor)
                    }
                    Text("No analytics or tracking. Data stays on this iPhone unless you export a backup or allow your AI coach service.")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .navigationTitle("Settings")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func settingsRow(_ title: String, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize {
                IconTile(systemImage: symbol, color: color, size: 29)
            }
            Text(title).font(.rowTitle)
        }
    }
}

struct TargetsSection: View {
    @Bindable var profile: Profile
    var body: some View {
        Section("Daily Targets") {
            field("Steps", $profile.stepGoal)
            field("Water (ml)", $profile.waterGoalMl)
            field("Calories", $profile.calorieGoal)
            field("Protein (g)", $profile.proteinGoal)
            field("Carbs (g)", $profile.carbGoal)
            field("Fat (g)", $profile.fatGoal)
            Stepper("Workouts per week: \(profile.workoutsPerWeek)", value: $profile.workoutsPerWeek, in: 1...7)
            Toggle("Metric units (kg / cm)", isOn: $profile.metric)
        }
    }

    private func field(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.rowDetail)
        }
    }
}

struct ReminderSettings: View {
    @AppStorage("remindWater") private var water = false
    @AppStorage("remindWeigh") private var weigh = false
    @AppStorage("remindWorkout") private var workout = false
    @State private var message = ""

    var body: some View {
        Form {
            Section {
                Toggle("Water, every 3 hours 9 am to 6 pm", isOn: $water)
                Toggle("Weigh in at 7:30 am", isOn: $weigh)
                Toggle("Workout nudge at 6 pm (Mon, Wed, Fri)", isOn: $workout)
            } footer: {
                if !message.isEmpty { Text(message) }
            }
        }
        .navigationTitle("Reminders")
        .onChange(of: [water, weigh, workout]) {
            Task { message = await Reminders.schedule(water: water, weigh: weigh, workout: workout) }
        }
    }
}

struct DataView: View {
    @Environment(\.modelContext) private var context
    @State private var document: ExportDocument?
    @State private var type = UTType.json
    @State private var filename = "PulseFit"
    @State private var exporting = false
    @State private var importing = false
    @State private var erasing = false
    @State private var message = ""

    var body: some View {
        Form {
            Section {
                Button("Create Full Backup (JSON)", systemImage: "square.and.arrow.up") {
                    do { export(try JSONEncoder().encode(Backup.make(context)), .json, "PulseFit-backup") }
                    catch { message = error.localizedDescription }
                }
                Button("Export CSV", systemImage: "tablecells") {
                    export(Data(Backup.allCSV(context).utf8), .commaSeparatedText, "PulseFit-data")
                }
                Button("Restore From Backup", systemImage: "arrow.down.doc") { importing = true }
                if !message.isEmpty { Text(message).font(.note) }
            } footer: {
                Text("Choose iCloud Drive in the Files sheet to keep a copy off this phone. Deleting the app erases its data, so back up first. Backups are not encrypted and do not include your API key.")
            }
            Section {
                Button("Erase All Data", role: .destructive) { erasing = true }
            }
        }
        .navigationTitle("Data Management")
        .fileExporter(isPresented: $exporting, document: document, contentType: type, defaultFilename: filename) { result in
            if case .failure(let error) = result { message = error.localizedDescription } else { message = "Saved." }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let count = try Backup.restore(from: result.get(), into: context)
                message = "Added \(count) records. Existing records were kept."
            } catch { message = error.localizedDescription }
        }
        .confirmationDialog("Erase everything? This cannot be undone.", isPresented: $erasing, titleVisibility: .visible) {
            Button("Erase All Data", role: .destructive, action: erase)
        } message: {
            Text("All workouts, weight logs, photos, chats, and goals stored in PulseFit on this iPhone will be deleted.")
        }
    }

    private func export(_ data: Data, _ kind: UTType, _ name: String) {
        document = ExportDocument(data: data)
        type = kind
        filename = name + "-" + Date.now.formatted(.iso8601.year().month().day())
        exporting = true
    }

    private func erase() {
        do {
            for model in SchemaV1.models { try context.delete(model: model) }
            try context.save()
            Keychain.save("")
            HealthService.shared.cache = HealthExtrasCache()
            HealthService.shared.cache.save()
            message = "All PulseFit data erased."
        } catch {
            message = error.localizedDescription
        }
    }
}

struct ReportsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SavedReport.date, order: .reverse) private var reports: [SavedReport]
    @State private var period = "Week"
    @State private var from = Date.now.addingTimeInterval(-30 * Analytics.day)
    @State private var to = Date.now
    @State private var includeAI = false
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        List {
            Section("New Report") {
                Picker("Period", selection: $period) {
                    ForEach(["Week", "Month", "Year", "Custom"], id: \.self) { Text($0) }
                }
                .pickerStyle(.segmented)
                if period == "Custom" {
                    DatePicker("From", selection: $from, in: ...to, displayedComponents: .date)
                    DatePicker("To", selection: $to, in: ...Date.now, displayedComponents: .date)
                }
                Toggle("Include AI observations", isOn: $includeAI)
                Button(busy ? "Creating…" : "Create Report", systemImage: "doc.badge.plus") {
                    Task { await create() }
                }
                .disabled(busy)
                if !message.isEmpty { Text(message).font(.note) }
            }
            Section("Saved Reports") {
                if reports.isEmpty {
                    Text("No saved reports yet.").font(.note).foregroundStyle(Color.inkSecondary)
                }
                ForEach(reports) { report in
                    NavigationLink {
                        ReportDetail(report: report)
                    } label: {
                        HStack(spacing: 12) {
                            IconTile(systemImage: "doc.richtext.fill", color: CardPalette.lavender.tileColor, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(report.title).font(.rowTitle)
                                Text(report.summary).font(.note).foregroundStyle(Color.inkSecondary)
                            }
                        }
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            context.delete(report)
                            try? context.save()
                        }
                    }
                }
            }
        }
        .navigationTitle("PDF Reports")
    }

    private func create() async {
        busy = true
        defer { busy = false }
        message = ""
        let days: Double = period == "Week" ? 7 : period == "Month" ? 30 : 365
        let end = period == "Custom" ? (Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: to) ?? to) : Date.now
        let start = period == "Custom" ? Calendar.current.startOfDay(for: from) : end.addingTimeInterval(-days * Analytics.day)
        var observations = ""
        if includeAI {
            do {
                let question = "Give short observations on my progress between \(start.formatted(date: .abbreviated, time: .omitted)) and \(end.formatted(date: .abbreviated, time: .omitted))."
                observations = try await CoachService.reply(to: question, history: [], context: context).text
            } catch {
                message = "Created without AI text: \(error.localizedDescription)"
            }
        }
        let result = ReportBuilder.build(context: context, from: start, to: end, observations: observations)
        context.insert(SavedReport(title: "\(period) report, \(end.formatted(date: .abbreviated, time: .omitted))", summary: result.summary, pdf: result.pdf))
        try? context.save()
    }
}

struct ReportDetail: View {
    let report: SavedReport
    @State private var exporting = false
    var body: some View {
        PDFPreview(data: report.pdf)
            .navigationTitle(report.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save or Share", systemImage: "square.and.arrow.up") { exporting = true }
                }
            }
            .fileExporter(isPresented: $exporting, document: ExportDocument(data: report.pdf), contentType: .pdf, defaultFilename: "PulseFit-report") { _ in }
    }
}

struct PDFPreview: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(data: data)
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}
