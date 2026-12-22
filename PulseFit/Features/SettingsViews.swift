import SwiftUI
import SwiftData
import PDFKit
import UniformTypeIdentifiers

struct SettingsView: View {
    var embedded: Bool = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var profiles: [Profile]
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("accent") private var accent = AccentChoice.ocean.rawValue
    @AppStorage("faceLock") private var faceLock = false
    @AppStorage("fontStyle") private var font = "system"
    @AppStorage("startTab") private var startTab = "health"
    @AppStorage("defaultRest") private var defaultRest = 90
    @AppStorage("autoRest") private var autoRest = true
    @State private var importing = false

    private var health: HealthService { .shared }
    private var selectedAccent: AccentChoice {
        if accent == "orange" { return .coral }
        return AccentChoice(rawValue: accent) ?? .ocean
    }

    @ViewBuilder var body: some View {
        if embedded { form } else { NavigationStack { form } }
    }

    private var form: some View {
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

                Section("Customize") {
                    Picker("Open app on", selection: $startTab) {
                        Text("Health").tag("health")
                        Text("Home").tag("home")
                        Text("Workout").tag("workouts")
                        Text("Profile").tag("profile")
                    }
                    Picker("Font", selection: $font) {
                        Text("System").tag("system")
                        Text("Rounded").tag("rounded")
                        Text("Serif").tag("serif")
                        Text("Mono").tag("mono")
                    }
                    NavigationLink("Home Screen") { CustomizeHomeView() }
                }

                Section("Workout") {
                    Toggle("Start rest timer after a set", isOn: $autoRest)
                    Stepper("Default rest: \(defaultRest.clock)", value: $defaultRest, in: 15...600, step: 15)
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
                        HStack(spacing: 12) {
                            if !dynamicTypeSize.isAccessibilitySize {
                                IconTile(systemImage: "waveform.path.ecg", color: CardPalette.ocean.tileColor, size: 29)
                            }
                            Text("Google Health").font(.rowTitle)
                            Spacer()
                            StatusPill(
                                text: GoogleHealth.connected ? "On" : "Off",
                                symbol: GoogleHealth.connected ? "checkmark.circle.fill" : "circle.dashed",
                                color: GoogleHealth.connected ? .success : .inkSecondary
                            )
                        }
                    }
                    NavigationLink {
                        CoachSettingsView(embedded: true)
                    } label: {
                        let current = CoachSettings.current
                        HStack(spacing: 12) {
                            if !dynamicTypeSize.isAccessibilitySize {
                                IconTile(systemImage: "sparkles", color: .actionBlue, size: 29)
                            }
                            Text("AI Coach (Gemini)").font(.rowTitle)
                            Spacer()
                            Text(current.provider == .gemini ? "Gemini" : current.provider == .onDevice ? "On-device" : "Custom")
                                .font(.note)
                                .foregroundStyle(Color.inkSecondary)
                        }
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
                    Button { importing = true } label: {
                        settingsRow("Import Hevy CSV", "square.and.arrow.down.fill", CardPalette.indigo.tileColor)
                    }
                    NavigationLink {
                        WidgetsGuideView()
                    } label: {
                        settingsRow("Home & Lock Widgets", "square.grid.2x2.fill", CardPalette.coral.tileColor)
                    }
                    NavigationLink {
                        UpdatesView()
                    } label: {
                        settingsRow("App Updates", "arrow.down.app.fill", CardPalette.ocean.tileColor)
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
            .sheet(isPresented: $importing) { HevyImportView() }
            .closeButton(isVisible: !embedded)
            .toolbar {
                if !embedded {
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
    @AppStorage("remindWeigh") private var weigh = false
    @AppStorage("remindWorkout") private var workout = false
    @State private var message = ""

    var body: some View {
        Form {
            Section {
                Toggle("Weigh in at 7:30 am", isOn: $weigh)
                Toggle("Workout nudge at 6 pm (Mon, Wed, Fri)", isOn: $workout)
            } footer: {
                if !message.isEmpty { Text(message) }
            }
        }
        .navigationTitle("Reminders")
        .onChange(of: [weigh, workout]) {
            Task { message = await Reminders.schedule(weigh: weigh, workout: workout) }
        }
    }
}

struct WidgetsGuideView: View {
    var body: some View {
        Form {
            Section("Available Widgets") {
                LabeledContent("Daily Progress", value: "Small, Medium, Lock Screen")
                LabeledContent("Weight & Workouts", value: "Small, Medium")
            }
            Section("How to Add") {
                Text("1. Touch and hold your iPhone Home Screen or Lock Screen.\n2. Tap Edit → Add Widget.\n3. Search for PulseFit and choose your layout.")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }
            Section("Note for Free Apple ID Sideloads") {
                Text("Widgets share data using the App Group group.com.pulsefit.tracker. If your sideload tool strips App Groups on a free Apple ID, widgets may show empty values until you refresh with SideStore/AltStore or a paid team.")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }
        }
        .navigationTitle("Widgets")
    }
}

struct UpdatesView: View {
    @Environment(\.openURL) private var openURL
    @AppStorage("updateRepo") private var repo = ""
    @State private var checking = false
    @State private var status = ""
    @State private var release: AppReleaseInfo?
    @State private var isNewer = false

    var body: some View {
        Form {
            Section("Installed Version") {
                LabeledContent("Version", value: UpdateChecker.currentVersion)
                LabeledContent("Build", value: UpdateChecker.currentBuild)
            }

            Section {
                TextField("GitHub repo (owner/repo)", text: $repo)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    checkNow()
                } label: {
                    Label(checking ? "Checking…" : "Check for Updates", systemImage: "arrow.clockwise")
                }
                .disabled(checking || repo.trimmingCharacters(in: .whitespaces).isEmpty)
                if !status.isEmpty {
                    Text(status)
                        .font(.note)
                        .foregroundStyle(isNewer ? Color.success : Color.inkSecondary)
                }
            } header: {
                Text("GitHub Releases")
            } footer: {
                Text("Stock iOS blocks apps from silently replacing their own IPA. Use SideStore or AltStore below to install updates on-device without a PC.")
            }

            if let release {
                Section("Latest Release: \(release.tag)") {
                    if !release.notes.isEmpty {
                        Text(release.notes)
                            .font(.note)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    if let sideStore = release.sideStoreURL {
                        Button("Install with SideStore (No PC)", systemImage: "arrow.down.circle.fill") {
                            openURL(sideStore)
                        }
                    }
                    if let altStore = release.altStoreURL {
                        Button("Install with AltStore", systemImage: "arrow.down.circle") {
                            openURL(altStore)
                        }
                    }
                    if let ipa = release.ipaURL {
                        Button("Download IPA in Safari", systemImage: "safari") {
                            openURL(ipa)
                        }
                    }
                    Button("Open Release Page", systemImage: "link") {
                        openURL(release.releaseURL)
                    }
                }
            }
        }
        .navigationTitle("App Updates")
    }

    private func checkNow() {
        checking = true
        status = ""
        let targetRepo = repo
        Task {
            do {
                let result = try await UpdateChecker.check(repo: targetRepo)
                release = result.latest
                isNewer = result.isNewer
                status = result.isNewer
                    ? "Update available: \(result.latest.tag)"
                    : "You're up to date (\(result.latest.tag))."
            } catch {
                isNewer = false
                status = "Couldn't check releases: \(error.localizedDescription)"
            }
            checking = false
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
                Button("Export Workouts (Hevy CSV)", systemImage: "tablecells") {
                    export(Data(Backup.hevyCSV(context).utf8), .commaSeparatedText, "PulseFit-workouts")
                }
                Button("Export Routines (JSON)", systemImage: "list.bullet.clipboard") {
                    do { export(try JSONEncoder().encode(Backup.routinesOnly(context)), .json, "PulseFit-routines") }
                    catch {}
                }
                Button("Import Backup or Routines", systemImage: "arrow.down.doc") { importing = true }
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
            for model in SchemaV2.models { try context.delete(model: model) }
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
