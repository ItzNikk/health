import SwiftUI
import SwiftData

struct WorkoutDraft: Identifiable {
    let id = UUID()
    let routine: Routine?
}

/// The unfinished workout, kept on disk so it survives iOS closing the app.
struct SavedWorkout: Codable, Equatable {
    var name, kind: String
    var date, started: Date
    var minutes, distance, calories, notes: String
    var exercises: [ExerciseLog]

    private static var url: URL { URL.applicationSupportDirectory.appending(path: "workout-in-progress.json") }
    static func load() -> SavedWorkout? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SavedWorkout.self, from: data)
    }
    func store() { try? JSONEncoder().encode(self).write(to: Self.url, options: .atomic) }
    static func clear() { try? FileManager.default.removeItem(at: url) }
}

struct WorkoutsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Routine.name) private var routines: [Routine]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @State private var draft: WorkoutDraft?
    @State private var editing: Routine?
    @State private var day = Date.now
    @State private var filterByDay = false

    private var history: [Workout] {
        filterByDay ? workouts.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } : workouts
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(SavedWorkout.load() == nil ? "Start empty workout" : "Resume workout", systemImage: "play.fill") { draft = WorkoutDraft(routine: nil) }
                        .font(.headline)
                }
                Section("My routines") {
                    ForEach(routines) { routine in routineRow(routine) }
                    Button("New routine", systemImage: "plus") {
                        let routine = Routine(name: "New routine", exercises: [])
                        context.insert(routine)
                        editing = routine
                    }
                    Menu("Add from template", systemImage: "square.on.square") {
                        ForEach(Catalog.templates, id: \.name) { template in
                            Button(template.name) { context.insert(Routine(name: template.name, exercises: Catalog.plan(template.exercises))) }
                        }
                    }
                }
                Section("History") {
                    Toggle("Show one day", isOn: $filterByDay.animation())
                    if filterByDay {
                        DatePicker("Day", selection: $day, displayedComponents: .date).datePickerStyle(.graphical)
                    }
                    if history.isEmpty { Text("No workouts yet.") }
                    ForEach(history) { workout in
                        NavigationLink { WorkoutDetail(workout: workout) } label: { WorkoutRow(workout: workout) }
                            .swipeActions { Button("Delete", role: .destructive) { context.delete(workout) } }
                    }
                }
            }
            .screenStyle()
            .navigationTitle("Workouts")
            .fullScreenCover(item: $draft) { WorkoutEditor(routine: $0.routine) }
            .sheet(item: $editing) { RoutineEditor(routine: $0) }
        }
    }

    private func routineRow(_ routine: Routine) -> some View {
        Button {
            draft = WorkoutDraft(routine: routine)
        } label: {
            VStack(alignment: .leading) {
                Text(routine.name).font(.headline)
                Text(routine.exercises.map(\.name).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .swipeActions {
            Button("Delete", role: .destructive) { context.delete(routine) }
            Button("Edit") { editing = routine }
            Button("Duplicate") { context.insert(Routine(name: routine.name + " copy", exercises: routine.exercises)) }
        }
    }
}

struct WorkoutRow: View {
    let workout: Workout
    var body: some View {
        VStack(alignment: .leading) {
            Text(workout.name).font(.headline)
            Text("\(workout.date.formatted(date: .abbreviated, time: .shortened)) · \(workout.kind) · \(workout.minutes.clean) min")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct WorkoutDetail: View {
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    let workout: Workout
    private var units: Units { Units(metric: profiles.first?.metric ?? true) }

    var body: some View {
        List {
            Section {
                LabeledContent("Duration", value: "\(workout.minutes.clean) min")
                if workout.distanceKm > 0 { LabeledContent("Distance", value: "\(workout.distanceKm.clean) km") }
                if workout.calories > 0 { LabeledContent("Energy", value: "\(workout.calories.clean) kcal") }
                LabeledContent("Volume", value: units.weightText(Analytics.volume(workout.exercises)))
                if !workout.notes.isEmpty { Text(workout.notes) }
            }
            ForEach(workout.exercises) { exercise in
                Section(exercise.name) {
                    ForEach(exercise.sets.filter(\.done)) { set in
                        Text("\(set.reps) reps × \(units.weightText(set.kg))")
                    }
                    if let old = previous(exercise.name) {
                        let change = Analytics.volume([exercise]) - Analytics.volume([old])
                        Text("Volume vs previous: \(change >= 0 ? "+" : "")\(units.weightText(change))").font(.caption)
                    }
                    if !exercise.notes.isEmpty { Text(exercise.notes).font(.caption) }
                }
            }
        }
        .screenStyle()
        .navigationTitle(workout.name)
    }

    private func previous(_ name: String) -> ExerciseLog? {
        workouts.filter { $0.date < workout.date }.lazy.compactMap { $0.exercises.first { $0.name == name } }.first
    }
}

struct WorkoutEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var history: [Workout]
    let routine: Routine?

    init(routine: Routine?) {
        self.routine = routine
    }

    @State private var name = "Workout"
    @State private var kind = "Strength"
    @State private var date = Date.now
    @State private var started = Date.now
    @State private var minutes = ""
    @State private var distance = ""
    @State private var calories = ""
    @State private var notes = ""
    @State private var exercises: [ExerciseLog] = []
    @State private var picking = false
    @State private var confirmDiscard = false
    @State private var restSeconds = 90
    @State private var restEnd: Date?
    @State private var restDone = 0

    private var snapshot: SavedWorkout {
        SavedWorkout(name: name, kind: kind, date: date, started: started, minutes: minutes,
                     distance: distance, calories: calories, notes: notes, exercises: exercises)
    }
    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var isCardio: Bool { kind == "Running" || kind == "Cycling" || kind == "Cardio" }
    private var canSave: Bool { exercises.contains { $0.sets.contains(where: \.done) } || (minutes.number ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                details
                ForEach($exercises) { $exercise in exerciseSection($exercise) }
                Section { Button("Add exercise", systemImage: "plus") { picking = true } }
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { confirmDiscard = true } }
                ToolbarItem(placement: .confirmationAction) { Button("Finish", action: save).disabled(!canSave) }
            }
            .safeAreaInset(edge: .bottom) { restBar }
            .sheet(isPresented: $picking) { ExercisePicker { exercises.append($0) } }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard) {
                Button("Discard", role: .destructive) { SavedWorkout.clear(); dismiss() }
            }
            .interactiveDismissDisabled()
            .sensoryFeedback(.success, trigger: restDone)
            .task(id: restEnd) {
                guard let end = restEnd else { return }
                try? await Task.sleep(for: .seconds(max(end.timeIntervalSinceNow, 0)))
                guard !Task.isCancelled else { return }
                restEnd = nil
                restDone += 1
            }
            .onChange(of: snapshot) { _, new in new.store() }
            .onAppear {
                // An unfinished workout always comes back first: Finish or Discard it to start another.
                if let s = SavedWorkout.load() {
                    (name, kind, date, started) = (s.name, s.kind, s.date, s.started)
                    (minutes, distance, calories, notes) = (s.minutes, s.distance, s.calories, s.notes)
                    exercises = s.exercises
                    return
                }
                guard let routine, exercises.isEmpty else { return }
                name = routine.name
                exercises = routine.exercises.map { planned in
                    var copy = planned
                    if let last = lastLog(planned.name) { copy.sets = last.sets }
                    copy.sets = copy.sets.map { SetLog(reps: $0.reps, kg: $0.kg) }
                    return copy
                }
            }
        }
    }

    private var details: some View {
        Section {
            TextField("Name", text: $name)
            Picker("Type", selection: $kind) { ForEach(Catalog.kinds, id: \.self) { Text($0) } }
            DatePicker("Date", selection: $date, in: ...Date.now)
            LabeledContent("Timer") { Text(started, style: .timer).monospacedDigit() }
            NumberRow(title: "Duration (blank uses timer)", text: $minutes, unit: "min")
            if isCardio { NumberRow(title: "Distance", text: $distance, unit: "km") }
            NumberRow(title: "Energy (optional)", text: $calories, unit: "kcal")
            TextField("Notes", text: $notes, axis: .vertical)
        }
    }

    private func exerciseSection(_ exercise: Binding<ExerciseLog>) -> some View {
        Section {
            ForEach(exercise.sets) { $set in
                HStack {
                    Stepper("\(set.reps) reps", value: $set.reps, in: 0...200)
                    TextField(units.weight, value: Binding(get: { units.show(kg: set.kg) }, set: { set.kg = units.kg(max($0, 0)) }),
                              format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad).frame(width: 60).multilineTextAlignment(.trailing)
                    Text(units.weight).font(.caption)
                    Button {
                        set.done.toggle()
                        if set.done { restEnd = Date.now.addingTimeInterval(Double(restSeconds)) }
                    } label: {
                        Image(systemName: set.done ? "checkmark.circle.fill" : "circle").font(.title2)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(set.done ? "Set done" : "Mark set done")
                }
            }
            HStack {
                Button("Add set") {
                    let last = exercise.wrappedValue.sets.last
                    exercise.wrappedValue.sets.append(SetLog(reps: last?.reps ?? 10, kg: last?.kg ?? 0))
                }
                Spacer()
                Button("Remove", role: .destructive) { exercises.removeAll { $0.id == exercise.wrappedValue.id } }
            }
            .buttonStyle(.borderless)
            TextField("Exercise notes", text: exercise.notes)
        } header: {
            Text(exercise.wrappedValue.name)
        } footer: {
            Text(Analytics.overloadSuggestion(last: lastLog(exercise.wrappedValue.name)?.sets ?? []))
        }
    }

    private var restBar: some View {
        HStack {
            if let restEnd {
                Label { Text(restEnd, style: .timer).monospacedDigit() } icon: { Image(systemName: "timer") }
                Button("Skip") { self.restEnd = nil }
            } else {
                Stepper("Rest \(restSeconds) s", value: $restSeconds, in: 15...600, step: 15)
            }
        }
        .padding()
        .glassEffect()
        .padding(.horizontal)
    }

    private func lastLog(_ exercise: String) -> ExerciseLog? {
        history.lazy.compactMap { $0.exercises.first { $0.name == exercise } }.first
    }

    private func save() {
        let elapsed = (Date.now.timeIntervalSince(started) / 60).rounded()
        let workout = Workout(date: date, name: name.isEmpty ? kind : name, kind: kind, minutes: minutes.number ?? max(elapsed, 1),
                              distanceKm: distance.number ?? 0, calories: calories.number ?? 0, notes: notes, exercises: exercises)
        context.insert(workout)
        // Keep the draft if the database write fails.
        if (try? context.save()) != nil { SavedWorkout.clear() }
        let start = workout.date, length = workout.minutes, type = workout.kind
        Task { await HealthService.shared.writeWorkout(kind: type, start: start, minutes: length) }
        GoalEngine.evaluate(context: context)
        dismiss()
    }
}

struct ExercisePicker: View {
    @Environment(\.dismiss) private var dismiss
    let pick: (ExerciseLog) -> Void
    @State private var search = ""
    @State private var homeOnly = false
    @State private var muscle = "Other"

    private var results: [ExerciseInfo] {
        Catalog.exercises.filter { (!homeOnly || $0.atHome) && (search.isEmpty || $0.name.localizedStandardContains(search)) }
    }

    var body: some View {
        NavigationStack {
            List {
                Toggle("Home exercises only", isOn: $homeOnly)
                if !search.isEmpty {
                    Section("Custom") {
                        Picker("Muscle group", selection: $muscle) { ForEach(Catalog.muscles, id: \.self) { Text($0) } }
                        Button("Add “\(search)”") { choose(ExerciseLog(name: search, muscle: muscle)) }
                    }
                }
                ForEach(results) { info in
                    Button { choose(ExerciseLog(name: info.name, muscle: info.muscle)) } label: {
                        LabeledContent(info.name, value: info.muscle)
                    }
                }
            }
            .searchable(text: $search)
            .navigationTitle("Exercises")
        }
    }

    private func choose(_ log: ExerciseLog) {
        pick(log)
        dismiss()
    }
}

struct RoutineEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var routine: Routine
    @State private var picking = false

    var body: some View {
        NavigationStack {
            List {
                TextField("Routine name", text: $routine.name)
                ForEach(routine.exercises) { exercise in
                    LabeledContent(exercise.name, value: "\(exercise.sets.count) sets")
                }
                .onDelete { routine.exercises.remove(atOffsets: $0) }
                .onMove { routine.exercises.move(fromOffsets: $0, toOffset: $1) }
                Button("Add exercise", systemImage: "plus") { picking = true }
            }
            .navigationTitle("Edit routine")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $picking) { ExercisePicker { routine.exercises.append($0) } }
        }
    }
}
