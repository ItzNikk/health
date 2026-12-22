import SwiftUI
import SwiftData

/// Searchable exercise library combining built-in `Catalog.exercises` and user-created `CustomExercise` items.
struct ExercisePicker: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \CustomExercise.name) private var customExercises: [CustomExercise]

    let pick: (ExerciseLog) -> Void

    @State private var search = ""
    @State private var selectedEquipment = "All"
    @State private var selectedMuscle = "All"
    @State private var showingNewCustom = false
    @State private var detail: ExerciseRef?
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]

    private let equipmentFilters = ["All", "Barbell", "Dumbbell", "Cable", "Machine", "Bodyweight", "Kettlebell", "Other"]
    private var muscleFilters: [String] { ["All"] + Catalog.muscles }

    private var trimmedSearch: String {
        search.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredCustom: [CustomExercise] {
        customExercises.filter { exercise in
            let matchesSearch = trimmedSearch.isEmpty
                || exercise.name.localizedStandardContains(trimmedSearch)
                || exercise.muscle.localizedStandardContains(trimmedSearch)
                || exercise.equipment.localizedStandardContains(trimmedSearch)
            let matchesMuscle = selectedMuscle == "All" || exercise.muscle == selectedMuscle
            let matchesEquipment = selectedEquipment == "All"
                || exercise.equipment.localizedCaseInsensitiveCompare(selectedEquipment) == .orderedSame
                || (selectedEquipment == "Bodyweight" && exercise.isBodyweight)
            return matchesSearch && matchesMuscle && matchesEquipment
        }
    }

    private var filteredLibrary: [ExerciseInfo] {
        Catalog.exercises.filter { info in
            let matchesSearch = trimmedSearch.isEmpty
                || info.name.localizedStandardContains(trimmedSearch)
                || info.muscle.localizedStandardContains(trimmedSearch)
                || info.equipment.localizedStandardContains(trimmedSearch)
            let matchesMuscle = selectedMuscle == "All" || info.muscle == selectedMuscle
            let matchesEquipment = selectedEquipment == "All"
                || info.equipment.localizedCaseInsensitiveCompare(selectedEquipment) == .orderedSame
            return matchesSearch && matchesMuscle && matchesEquipment
        }
    }

    private var recent: [String] {
        var seen: [String] = []
        for exercise in workouts.prefix(10).flatMap(\.exercises) where !seen.contains(exercise.name) { seen.append(exercise.name) }
        return Array(seen.prefix(8))
    }

    var body: some View {
        NavigationStack {
            List {
                HStack(spacing: 10) {
                    filterMenu("All Equipment", equipmentFilters, $selectedEquipment)
                    filterMenu("All Muscles", muscleFilters, $selectedMuscle)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                if trimmedSearch.isEmpty && selectedMuscle == "All" && selectedEquipment == "All" && !recent.isEmpty {
                    Section("Recent Exercises") {
                        ForEach(recent, id: \.self) { name in
                            row(name, muscle(of: name))
                        }
                    }
                }
                Section("All Exercises") {
                    ForEach(filteredCustom) { exercise in
                        row(exercise.name, exercise.muscle, notes: exercise.notes, isCustom: true)
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    context.delete(exercise)
                                    try? context.save()
                                }
                            }
                    }
                    ForEach(filteredLibrary) { info in
                        row(info.name, info.muscle)
                    }
                    if filteredCustom.isEmpty && filteredLibrary.isEmpty {
                        Button("Create “\(trimmedSearch)”") { showingNewCustom = true }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appCanvas)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercise")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Create") { showingNewCustom = true } }
            }
            .sheet(item: $detail) { ExerciseDetailSheet(name: $0.name) }
            .sheet(isPresented: $showingNewCustom) {
                NewCustomExerciseSheet(initialName: trimmedSearch) { created in
                    add(created.name, created.muscle, created.notes)
                }
            }
        }
    }

    private func muscle(of name: String) -> String {
        customExercises.first { $0.name == name }?.muscle ?? HevyImporter.inferredMuscle(for: name)
    }

    private func add(_ name: String, _ muscle: String, _ notes: String) {
        choose(ExerciseLog(name: name, muscle: muscle, notes: notes, sets: [SetLog()]))
    }

    private func filterMenu(_ all: String, _ options: [String], _ selection: Binding<String>) -> some View {
        Menu {
            Picker(all, selection: selection) {
                ForEach(options, id: \.self) { Text($0 == "All" ? all : $0).tag($0) }
            }
        } label: {
            Text(selection.wrappedValue == "All" ? all : selection.wrappedValue)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(Color.elevatedSurface, in: .rect(cornerRadius: 10))
        }
    }

    private func row(_ name: String, _ muscle: String, notes: String = "", isCustom: Bool = false) -> some View {
        HStack(spacing: 12) {
            Button { add(name, muscle, notes) } label: {
                HStack(spacing: 12) {
                    InitialsCircle(name: name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).foregroundStyle(Color.ink)
                        HStack(spacing: 6) {
                            Text(muscle)
                            if isCustom {
                                Text("Custom")
                                    .padding(.horizontal, 6)
                                    .background(Color.elevatedSurface, in: .rect(cornerRadius: 5))
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                    }
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button("Details", systemImage: "info.circle.fill") { detail = ExerciseRef(name: name) }
                .labelStyle(.iconOnly)
                .foregroundStyle(Color.inkSecondary)
                .buttonStyle(.borderless)
        }
        .listRowBackground(Color.clear)
    }

    private func choose(_ log: ExerciseLog) {
        pick(log)
        dismiss()
    }
}

struct NewCustomExerciseSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var initialName = ""
    var onSave: ((CustomExercise) -> Void)?

    @State private var name = ""
    @State private var muscle = "Chest"
    @State private var equipment = "Barbell"
    @State private var isBodyweight = false
    @State private var type = ExerciseType.weightReps
    @State private var notes = ""

    private let equipmentOptions = ["Barbell", "Dumbbell", "Cable", "Machine", "Bodyweight", "Kettlebell", "Other"]

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Exercise") {
                    TextField("Name (e.g., Bulgarian Split Squat)", text: $name)
                        .textInputAutocapitalization(.words)
                    Picker("Muscle Group", selection: $muscle) {
                        ForEach(Catalog.muscles, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Equipment", selection: $equipment) {
                        ForEach(equipmentOptions, id: \.self) { Text($0).tag($0) }
                    }
                    .onChange(of: equipment) { _, newValue in
                        if newValue == "Bodyweight" { isBodyweight = true }
                    }
                    Picker("Exercise Type", selection: $type) {
                        ForEach(ExerciseType.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section("Notes") {
                    TextField("Cues, setup, or grip details (optional)", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .scrollContentBackground(.hidden)
            .pulseScreen()
            .navigationTitle("New Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let created = CustomExercise(
                            name: trimmedName,
                            muscle: muscle,
                            equipment: isBodyweight ? "Bodyweight" : equipment,
                            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                            isBodyweight: isBodyweight
                        )
                        context.insert(created)
                        ExerciseType.custom[created.name] = type.rawValue
                        try? context.save()
                        onSave?(created)
                        dismiss()
                    }
                    .disabled(trimmedName.isEmpty)
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if name.isEmpty && !initialName.isEmpty {
                    name = initialName
                }
            }
        }
    }
}
