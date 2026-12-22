import SwiftUI
import SwiftData
import PDFKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("accent") private var accent = AccentChoice.orange.rawValue
    @AppStorage("faceLock") private var faceLock = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) { Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark") }
                    Picker("Accent", selection: $accent) { ForEach(AccentChoice.allCases) { Text($0.rawValue.capitalized).tag($0.rawValue) } }
                }
                if let profile = profiles.first { TargetsSection(profile: profile) }
                Section {
                    NavigationLink("Google Health") { GoogleHealthSettings() }
                    NavigationLink("Apple Health") { HealthSettings() }
                    NavigationLink("Reminders") { ReminderSettings() }
                    NavigationLink("Reports") { ReportsView() }
                    NavigationLink("Data management") { DataView() }
                }
                Section("Privacy") {
                    Toggle("Lock with Face ID", isOn: $faceLock)
                    Text("No analytics or tracking. Data stays on this iPhone unless you export it or allow your AI service.").font(.footnote)
                }
            }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct TargetsSection: View {
    @Bindable var profile: Profile
    var body: some View {
        Section("Daily targets") {
            field("Steps", $profile.stepGoal)
            field("Water (ml)", $profile.waterGoalMl)
            field("Calories", $profile.calorieGoal)
            field("Protein (g)", $profile.proteinGoal)
            field("Carbs (g)", $profile.carbGoal)
            field("Fat (g)", $profile.fatGoal)
            Stepper("Workouts per week: \(profile.workoutsPerWeek)", value: $profile.workoutsPerWeek, in: 1...7)
            Toggle("Metric units", isOn: $profile.metric)
        }
    }
    private func field(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing)
        }
    }
}

struct HealthSettings: View {
    @Environment(\.modelContext) private var context
    @State private var message = ""
    private var health: HealthService { .shared }

    var body: some View {
        Form {
            Section {
                LabeledContent("Status", value: health.syncing ? "Syncing…" : health.status)
                LabeledContent("Last sync", value: health.lastSync?.formatted() ?? "Never")
                Button("Sync now") { Task { await health.sync(context: context, days: 365) } }.disabled(health.syncing || !health.enabled)
                if !message.isEmpty { Text(message).font(.footnote) }
            } footer: { Text("Syncs when you open the app. To revoke access use Settings > Health > Data Access.") }
            Section("Read access, one at a time") {
                ForEach(HealthCategory.allCases) { category in
                    Button("Allow \(category.rawValue)") { Task { message = await health.request([category]) } }
                }
                Button("Allow all") { Task { message = await health.request(HealthCategory.allCases) } }
            }
            Section("Write access") {
                Button("Save my weight, water and workouts to Health") { Task { message = await health.requestWriting() } }
            }
        }
        .navigationTitle("Apple Health")
    }
}

struct ReminderSettings: View {
    @AppStorage("remindWater") private var water = false
    @AppStorage("remindWeigh") private var weigh = false
    @AppStorage("remindWorkout") private var workout = false
    @State private var message = ""

    var body: some View {
        Form {
            Toggle("Water, every 3 hours 9 am to 6 pm", isOn: $water)
            Toggle("Weigh in at 7:30 am", isOn: $weigh)
            Toggle("Workout nudge at 6 pm on Mon, Wed, Fri", isOn: $workout)
            if !message.isEmpty { Text(message).font(.footnote) }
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
                Button("Create full backup (JSON)") {
                    do { export(try JSONEncoder().encode(Backup.make(context)), .json, "PulseFit-backup") }
                    catch { message = error.localizedDescription }
                }
                Button("Export CSV") { export(Data(Backup.allCSV(context).utf8), .commaSeparatedText, "PulseFit-data") }
                Button("Restore from backup") { importing = true }
                if !message.isEmpty { Text(message) }
            } footer: {
                Text("Choose iCloud Drive in the Files sheet to keep a copy off this phone. Deleting the app erases its data, so back up first. Backups are not encrypted and do not include your API key.")
            }
            Section {
                Button("Erase all data", role: .destructive) { erasing = true }
            }
        }
        .navigationTitle("Data")
        .fileExporter(isPresented: $exporting, document: document, contentType: type, defaultFilename: filename) { result in
            if case .failure(let error) = result { message = error.localizedDescription } else { message = "Saved." }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let count = try Backup.restore(from: result.get(), into: context)
                message = "Added \(count) records. Existing records were kept."
            }
            catch { message = error.localizedDescription }
        }
        .confirmationDialog("Erase everything? This cannot be undone.", isPresented: $erasing, titleVisibility: .visible) {
            Button("Erase all data", role: .destructive, action: erase)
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
            Section("New report") {
                Picker("Period", selection: $period) { ForEach(["Week", "Month", "Year", "Custom"], id: \.self) { Text($0) } }.pickerStyle(.segmented)
                if period == "Custom" {
                    DatePicker("From", selection: $from, in: ...to, displayedComponents: .date)
                    DatePicker("To", selection: $to, in: ...Date.now, displayedComponents: .date)
                }
                Toggle("Include AI observations", isOn: $includeAI)
                Button(busy ? "Creating…" : "Create report") { Task { await create() } }.disabled(busy)
                if !message.isEmpty { Text(message).font(.footnote) }
            }
            Section("Saved") {
                ForEach(reports) { report in
                    NavigationLink {
                        ReportDetail(report: report)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(report.title)
                            Text(report.summary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions { Button("Delete", role: .destructive) { context.delete(report) } }
                }
            }
        }
        .navigationTitle("Reports")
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
            .toolbar { Button("Save or share", systemImage: "square.and.arrow.up") { exporting = true } }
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
