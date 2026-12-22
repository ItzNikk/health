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

    private var hasActiveFilters: Bool {
        !trimmedSearch.isEmpty || selectedEquipment != "All" || selectedMuscle != "All"
    }

    var body: some View {
        NavigationStack {
            List {
                filterSection

                if !filteredCustom.isEmpty {
                    Section("Custom Exercises") {
                        ForEach(filteredCustom) { exercise in
                            Button {
                                choose(ExerciseLog(
                                    name: exercise.name,
                                    muscle: exercise.muscle,
                                    notes: exercise.notes,
                                    sets: [SetLog(reps: 10, kg: 0, done: false, type: .working)],
                                    supersetGroup: nil,
                                    restSeconds: 90
                                ))
                            } label: {
                                exerciseRow(
                                    name: exercise.name,
                                    muscle: exercise.muscle,
                                    equipment: exercise.isBodyweight ? "Bodyweight" : exercise.equipment,
                                    isCustom: true
                                )
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    context.delete(exercise)
                                    try? context.save()
                                }
                            }
                        }
                    }
                }

                if !filteredLibrary.isEmpty {
                    Section("Library") {
                        ForEach(filteredLibrary) { info in
                            Button {
                                choose(ExerciseLog(
                                    name: info.name,
                                    muscle: info.muscle,
                                    notes: "",
                                    sets: [SetLog(reps: 10, kg: 0, done: false, type: .working)],
                                    supersetGroup: nil,
                                    restSeconds: 90
                                ))
                            } label: {
                                exerciseRow(
                                    name: info.name,
                                    muscle: info.muscle,
                                    equipment: info.equipment,
                                    isCustom: false
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if filteredCustom.isEmpty && filteredLibrary.isEmpty {
                    Section {
                        ContentUnavailableView {
                            Label("No Matching Exercises", systemImage: "magnifyingglass")
                        } description: {
                            Text(trimmedSearch.isEmpty
                                 ? "Try clearing your equipment or muscle filters."
                                 : "Create “\(trimmedSearch)” as a custom exercise to log it right away.")
                        } actions: {
                            if hasActiveFilters {
                                Button("Clear Filters") {
                                    withAnimation(.smooth(duration: 0.2)) {
                                        selectedEquipment = "All"
                                        selectedMuscle = "All"
                                        search = ""
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                            Button("New Custom Exercise", systemImage: "plus") {
                                showingNewCustom = true
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(CardPalette.indigo.tileColor)
                        }
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .pulseScreen()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .navigationTitle("Exercises")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewCustom = true
                    } label: {
                        Label("New Custom Exercise", systemImage: "plus")
                    }
                }
            }
            .sheet(item: $detail) { ExerciseDetailSheet(name: $0.name) }
            .sheet(isPresented: $showingNewCustom) {
                NewCustomExerciseSheet(initialName: trimmedSearch) { created in
                    choose(ExerciseLog(
                        name: created.name,
                        muscle: created.muscle,
                        notes: created.notes,
                        sets: [SetLog(reps: 10, kg: 0, done: false, type: .working)],
                        supersetGroup: nil,
                        restSeconds: 90
                    ))
                }
            }
        }
    }

    private var filterSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(equipmentFilters, id: \.self) { equipment in
                            FilterChip(
                                title: equipment,
                                isSelected: selectedEquipment == equipment,
                                tint: CardPalette.indigo.tileColor
                            ) {
                                withAnimation(.smooth(duration: 0.2)) {
                                    selectedEquipment = equipment
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(muscleFilters, id: \.self) { muscle in
                            let tint = muscle == "All" ? CardPalette.mint.tileColor : CardPalette.forKey(muscle).tileColor
                            FilterChip(
                                title: muscle,
                                isSelected: selectedMuscle == muscle,
                                tint: tint
                            ) {
                                withAnimation(.smooth(duration: 0.2)) {
                                    selectedMuscle = muscle
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func exerciseRow(name: String, muscle: String, equipment: String, isCustom: Bool) -> some View {
        let palette = CardPalette.forKey(muscle)
        return HStack(spacing: 12) {
            IconTile(
                systemImage: equipmentSymbol(equipment),
                color: palette.tileColor,
                size: 32
            )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                    if isCustom {
                        Text("Custom")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(CardPalette.indigo.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(CardPalette.indigo.tileColor.opacity(0.16), in: .capsule)
                    }
                }
                Text("\(muscle) · \(equipment)")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }
            Spacer(minLength: 8)
            Button { detail = ExerciseRef(name: name) } label: {
                Image(systemName: "info.circle").font(.symbolLarge).frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Details for \(name)")
            Image(systemName: "plus.circle.fill")
                .font(.symbolLarge)
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }

    private func equipmentSymbol(_ equipment: String) -> String {
        switch equipment.lowercased() {
        case "bodyweight": "figure.strengthtraining.functional"
        case "cable": "arrow.left.and.right"
        case "machine": "gearshape.2.fill"
        case "kettlebell": "scalemass.fill"
        case "dumbbell": "dumbbell.fill"
        default: "dumbbell.fill"
        }
    }

    private func choose(_ log: ExerciseLog) {
        pick(log)
        dismiss()
    }
}

private struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.badge)
                .foregroundStyle(isSelected ? Color.white : Color.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    isSelected ? AnyShapeStyle(tint) : AnyShapeStyle(Color.elevatedSurface),
                    in: .capsule
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? tint.opacity(0.6) : Color.cardBorder, lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
