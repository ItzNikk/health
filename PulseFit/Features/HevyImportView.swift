import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct HevyImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Workout.date, order: .reverse) private var existingWorkouts: [Workout]

    @State private var showFileImporter = false
    @State private var showPasteSheet = false
    @State private var pastedText = ""
    @State private var selectedFileName: String?
    @State private var preview: HevyImportPreview?
    @State private var errorMessage: String?
    @State private var importedCount: Int?
    @State private var isImporting = false

    private var existingExternalIDs: Set<String> {
        Set(existingWorkouts.map(\.externalID).filter { !$0.isEmpty })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerCard

                    if let importedCount {
                        successCard(count: importedCount)
                    } else if let errorMessage {
                        errorCard(message: errorMessage)
                    }

                    if let preview {
                        previewSummaryCard(preview)
                        if !preview.warnings.isEmpty {
                            warningsCard(preview.warnings)
                        }
                        if !preview.workouts.isEmpty {
                            workoutListPreview(preview.workouts)
                        }
                    } else if importedCount == nil && errorMessage == nil {
                        emptyStateCard
                    }

                    sampleFormatCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .padding(.bottom, 24)
            }
            .pulseScreen(mood: .night)
            .navigationTitle("Import Hevy")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .safeAreaInset(edge: .bottom) {
                if let preview, importedCount == nil {
                    importActionBar(preview)
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleFileSelection(result)
            }
            .sheet(isPresented: $showPasteSheet) {
                pasteTextSheet
            }
        }
    }

    // MARK: - Sections

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(systemImage: "square.and.arrow.down.fill", color: .info, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bring Your Hevy History")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                    Text(selectedFileName ?? "Choose a Hevy .csv or .txt file, or paste shared text.")
                        .font(.cardDetail)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
            }

            HStack(spacing: 10) {
                Button {
                    showFileImporter = true
                } label: {
                    Label(
                        selectedFileName == nil ? "Choose File" : "Another File",
                        systemImage: "doc.badge.plus"
                    )
                    .font(.buttonLabel)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.info)

                Button {
                    showPasteSheet = true
                } label: {
                    Label("Paste Text", systemImage: "doc.on.clipboard")
                        .font(.buttonLabel)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .tint(.info)
            }
        }
        .colorfulCard(.indigo, cornerRadius: 24, padding: 18)
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(Color.inkSecondary)
                .accessibilityHidden(true)
            Text("No file selected")
                .font(.cardTitle)
                .foregroundStyle(Color.ink)
            Text("Pick a Hevy workout export CSV. You will see a full summary of new workouts and skipped duplicates before anything is saved.")
                .font(.cardDetail)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .colorfulCard(.neutral, cornerRadius: 24, padding: 18)
    }

    private func errorCard(message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.symbolLarge)
                .foregroundStyle(Color.critical)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Could not read CSV")
                    .font(.cardTitle)
                    .foregroundStyle(Color.ink)
                Text(message)
                    .font(.cardDetail)
                    .foregroundStyle(Color.inkSecondary)
            }
        }
        .colorfulCard(.coral, cornerRadius: 20, padding: 16)
    }

    private func successCard(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.symbolLarge)
                    .foregroundStyle(Color.success)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 0 ? "Nothing new to import" : "Imported \(count) \(count == 1 ? "workout" : "workouts")")
                        .font(.sectionTitle)
                        .foregroundStyle(Color.ink)
                    Text("Your Hevy workouts are saved locally and tagged with a Hevy badge.")
                        .font(.cardDetail)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .tint(.success)
                .frame(maxWidth: .infinity)
        }
        .colorfulCard(.mint, cornerRadius: 24, padding: 18)
    }

    private func previewSummaryCard(_ preview: HevyImportPreview) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionHeading("Import Preview", symbol: "checklist", color: .info)
                if preview.importedCount > 0 {
                    StatusPill(text: "Ready", symbol: "sparkles", color: .success)
                } else {
                    StatusPill(text: "Up to date", symbol: "checkmark", color: .inkSecondary)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                summaryTile(
                    title: "To Import",
                    value: "\(preview.importedCount)",
                    subtitle: preview.importedCount == 1 ? "workout" : "workouts",
                    color: .success
                )
                summaryTile(
                    title: "Duplicates Skipped",
                    value: "\(preview.skippedCount)",
                    subtitle: "already saved",
                    color: .warning
                )
                summaryTile(
                    title: "Exercises",
                    value: "\(preview.exerciseCount)",
                    subtitle: "logged blocks",
                    color: .info
                )
                summaryTile(
                    title: "Total Sets",
                    value: "\(preview.setCount)",
                    subtitle: "including warm-ups",
                    color: .strengthAccent
                )
            }

            if let range = preview.dateRange {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.metricCaption)
                        .foregroundStyle(Color.inkSecondary)
                    Text("\(range.lowerBound.formatted(date: .abbreviated, time: .omitted)) – \(range.upperBound.formatted(date: .abbreviated, time: .omitted))")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
        }
        .colorfulCard(.neutral, cornerRadius: 24, padding: 18)
    }

    private func summaryTile(title: String, value: String, subtitle: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.metricCaption)
                .foregroundStyle(Color.inkSecondary)
            Text(value)
                .font(.statNumber)
                .foregroundStyle(color)
            Text(subtitle)
                .font(.note)
                .foregroundStyle(Color.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.cardBorder, lineWidth: 1)
        )
    }

    private func warningsCard(_ warnings: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Notes (\(warnings.count))", systemImage: "info.circle.fill")
                .font(.sectionLabel)
                .foregroundStyle(Color.warning)
            ForEach(warnings.prefix(5), id: \.self) { warning in
                Text("• \(warning)")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }
            if warnings.count > 5 {
                Text("and \(warnings.count - 5) more…")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }
        }
        .colorfulCard(.solar, cornerRadius: 20, padding: 14)
    }

    private func workoutListPreview(_ workouts: [HevyParsedWorkout]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Workouts to Import", symbol: "dumbbell.fill", color: .strengthAccent)
            ForEach(workouts.prefix(8)) { item in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name)
                            .font(.rowTitle)
                            .foregroundStyle(Color.ink)
                        Text(item.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.note)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("\(item.exercises.count) ex · \(item.setCount) sets")
                            .font(.rowDetail)
                            .foregroundStyle(Color.ink)
                        if item.minutes > 0 {
                            Text("\(Int(item.minutes)) min")
                                .font(.note)
                                .foregroundStyle(Color.inkSecondary)
                        }
                    }
                }
                .padding(.vertical, 6)
                if item.id != workouts.prefix(8).last?.id {
                    Divider().overlay(Color.cardBorder)
                }
            }
            if workouts.count > 8 {
                Text("+ \(workouts.count - 8) more workouts")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
                    .padding(.top, 2)
            }
        }
        .colorfulCard(.neutral, cornerRadius: 24, padding: 18)
    }

    private var sampleFormatCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("How to export from Hevy", systemImage: "questionmark.circle")
                .font(.sectionLabel)
                .foregroundStyle(Color.ink)
            Text("In Hevy, go to Profile → Settings → Export & Import Data → Export Workouts. PulseFit supports standard CSV columns:")
                .font(.note)
                .foregroundStyle(Color.inkSecondary)
            Text("title, start_time, end_time, description, exercise_title, superset_id, exercise_notes, set_index, set_type, weight_kg / weight_lbs, reps, distance_km, duration_seconds, rpe")
                .font(.caption.monospaced())
                .foregroundStyle(Color.inkSecondary)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .colorfulCard(.neutral, cornerRadius: 20, padding: 16)
    }

    private func importActionBar(_ preview: HevyImportPreview) -> some View {
        VStack(spacing: 0) {
            Button {
                runImport(preview)
            } label: {
                HStack(spacing: 8) {
                    if isImporting {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "arrow.down.circle.fill")
                    }
                    Text(
                        preview.importedCount > 0
                            ? "Import Now (\(preview.importedCount))"
                            : "No New Workouts"
                    )
                }
                .font(.buttonLabel)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.success)
            .disabled(preview.importedCount == 0 || isImporting)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(.ultraThinMaterial)
    }

    // MARK: - Actions

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        errorMessage = nil
        importedCount = nil
        preview = nil

        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            selectedFileName = url.lastPathComponent

            let needsStop = url.startAccessingSecurityScopedResource()
            defer {
                if needsStop { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let data = try Data(contentsOf: url)
                guard let content = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                    errorMessage = "The file encoding is not supported. Please use a UTF-8 .csv or .txt file."
                    return
                }
                preview = try HevyImporter.previewAuto(input: content, existingIDs: existingExternalIDs)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private var pasteTextSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Paste a workout summary shared from Hevy (.txt or copied text).")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
                TextEditor(text: $pastedText)
                    .font(.caption.monospaced())
                    .padding(8)
                    .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .frame(minHeight: 240)
                Spacer()
            }
            .padding(16)
            .pulseScreen(mood: .night)
            .navigationTitle("Paste Hevy Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showPasteSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Preview") {
                        showPasteSheet = false
                        errorMessage = nil
                        importedCount = nil
                        preview = nil
                        selectedFileName = "Pasted text"
                        do {
                            preview = try HevyImporter.previewAuto(input: pastedText, existingIDs: existingExternalIDs)
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func runImport(_ preview: HevyImportPreview) {
        isImporting = true
        defer { isImporting = false }
        do {
            importedCount = try HevyImporter.importInto(context, preview: preview)
            WidgetSnapshotWriter.write(context: context)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
