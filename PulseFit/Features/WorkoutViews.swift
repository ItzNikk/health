import SwiftUI
import SwiftData

struct WorkoutDraft: Identifiable {
    let id = UUID()
    let routine: Routine?
}

/// Unfinished workout persisted atomically so it survives app termination.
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
    func store() {
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
    }
    static func clear() { try? FileManager.default.removeItem(at: url) }
}

struct WorkoutsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(sort: \Routine.name) private var routines: [Routine]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]

    @State private var draft: WorkoutDraft?
    @State private var editing: Routine?
    @State private var day = Date.now
    @State private var filterByDay = false
    @State private var pulse = false

    private var history: [Workout] {
        filterByDay ? workouts.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } : workouts
    }
    private var hasDraft: Bool { SavedWorkout.load() != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    startHero
                        .staggeredAppear(index: 0)

                    routinesCard
                        .staggeredAppear(index: 1)

                    historyCard
                        .staggeredAppear(index: 2)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen()
            .navigationTitle("Workouts")
            .fullScreenCover(item: $draft) { WorkoutEditor(routine: $0.routine) }
            .sheet(item: $editing) { RoutineEditor(routine: $0) }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
        }
    }

    private var startHero: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                Image(systemName: hasDraft ? "play.circle.fill" : "bolt.heart.fill")
                    .font(.symbolHero)
                    .foregroundStyle(.white)
                    .symbolEffect(.pulse, isActive: pulse && !reduceMotion)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(hasDraft ? "Workout In Progress" : "Ready to Train?")
                        .font(.detailTitle)
                        .foregroundStyle(.white)
                    Text(hasDraft ? "Resume where you left off. Draft is saved on your iPhone." : "Track sets, rest timer, distance, and sync straight to Apple Health.")
                        .font(.cardDetail)
                        .foregroundStyle(Color.white.opacity(0.92))
                }
            }

            Button {
                draft = WorkoutDraft(routine: nil)
            } label: {
                Label(hasDraft ? "Resume Workout" : "Start Empty Workout", systemImage: "play.fill")
                    .font(.buttonLabel)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(Color(hex: 0xC2410C))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xEA580C), Color(hex: 0xF97316), Color(hex: 0xDB2777)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
        .shadow(color: Color(hex: 0xEA580C).opacity(0.28), radius: 16, x: 0, y: 8)
    }

    private var routinesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AdaptiveStack(alignment: .leading, spacing: 8) {
                SectionHeading("My Routines", symbol: "list.bullet.clipboard.fill", color: CardPalette.indigo.tileColor)
                Menu {
                    ForEach(Catalog.templates, id: \.name) { template in
                        Button(template.name) {
                            context.insert(Routine(name: template.name, exercises: Catalog.plan(template.exercises)))
                            try? context.save()
                        }
                    }
                } label: {
                    Label("Template", systemImage: "square.on.square")
                        .font(.metricCaption)
                }
                .buttonStyle(.glass)
            }

            if routines.isEmpty {
                Text("Add a routine or pick a built-in template like Push, Pull, Legs, or Home.")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                ForEach(routines) { routine in
                    routineRow(routine)
                    if routine.id != routines.last?.id { Divider() }
                }
            }

            Button {
                let routine = Routine(name: "New routine", exercises: [])
                context.insert(routine)
                editing = routine
            } label: {
                Label("New Routine", systemImage: "plus")
                    .font(.buttonLabel)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.glassProminent)
            .tint(CardPalette.indigo.tileColor)
        }
        .colorfulCard(.indigo)
    }

    private func routineRow(_ routine: Routine) -> some View {
        HStack(spacing: 10) {
            Button {
                draft = WorkoutDraft(routine: routine)
            } label: {
                HStack(spacing: 10) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        IconTile(systemImage: "dumbbell.fill", color: CardPalette.indigo.tileColor, size: 32)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(routine.name).font(.rowTitle).foregroundStyle(Color.ink)
                        Text(routine.exercises.isEmpty ? "No exercises yet" : routine.exercises.map(\.name).joined(separator: ", "))
                            .font(.note)
                            .foregroundStyle(Color.inkSecondary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    }
                    Spacer(minLength: 4)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            Menu {
                Button("Start Routine", systemImage: "play.fill") { draft = WorkoutDraft(routine: routine) }
                Button("Edit Routine", systemImage: "pencil") { editing = routine }
                Button("Duplicate", systemImage: "plus.square.on.square") {
                    context.insert(Routine(name: routine.name + " copy", exercises: routine.exercises))
                    try? context.save()
                }
                Button("Delete", systemImage: "trash", role: .destructive) {
                    context.delete(routine)
                    try? context.save()
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.symbolLarge)
                    .foregroundStyle(CardPalette.indigo.accent)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Options for \(routine.name)")
        }
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading("History", symbol: "clock.fill", color: CardPalette.mint.tileColor)
            Toggle("Filter by day", isOn: $filterByDay.animation(.smooth(duration: 0.25)))
                .tint(CardPalette.mint.tileColor)
            if filterByDay {
                DatePicker("Day", selection: $day, displayedComponents: .date)
                    .datePickerStyle(.graphical)
            }
            if history.isEmpty {
                ContentUnavailableView("No Workouts Yet", systemImage: "figure.run", description: Text("Tap Start Empty Workout above to log your first session."))
            } else {
                ForEach(history) { workout in
                    NavigationLink {
                        WorkoutDetail(workout: workout)
                    } label: {
                        WorkoutRow(workout: workout)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            context.delete(workout)
                            try? context.save()
                        }
                    }
                    if workout.id != history.last?.id { Divider() }
                }
            }
        }
        .colorfulCard(.neutral)
    }
}

struct WorkoutRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let workout: Workout

    private var symbol: String {
        switch workout.kind {
        case "Running": "figure.run"
        case "Cycling": "figure.outdoor.cycle"
        case "Home": "house.fill"
        case "Cardio": "heart.fill"
        default: "dumbbell.fill"
        }
    }

    private var palette: CardPalette { CardPalette.forKey(workout.kind) }

    var body: some View {
        AdaptiveStack(alignment: .leading, spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize {
                IconTile(systemImage: symbol, color: palette.tileColor, size: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.name).font(.rowTitle).foregroundStyle(Color.ink)
                Text("\(workout.date.formatted(date: .abbreviated, time: .shortened)) · \(workout.kind) · \(workout.minutes.clean) min")
                    .font(.note)
                    .foregroundStyle(Color.inkSecondary)
            }
            Spacer(minLength: 4)
            if workout.notes != "" && !workout.externalID.isEmpty && workout.name.contains("Apple Health") {
                StatusPill(text: "Health", symbol: "heart.fill", color: .healthAccent)
            } else {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.inkSecondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 48)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct WorkoutDetail: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    let workout: Workout
    @State private var confirmDelete = false

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    StatCard(title: "Duration", value: "\(workout.minutes.clean) min", symbol: "timer", palette: .sunset)
                    StatCard(title: "Volume", value: units.weightText(Analytics.volume(workout.exercises)), symbol: "dumbbell.fill", palette: .indigo)
                    if workout.distanceKm > 0 {
                        StatCard(title: "Distance", value: "\(workout.distanceKm.clean) km", symbol: "point.topleft.down.curvedto.point.bottomright.up", palette: .ocean)
                    }
                    if workout.calories > 0 {
                        StatCard(title: "Energy", value: "\(workout.calories.clean) kcal", symbol: "flame.fill", palette: .coral)
                    }
                }

                if !workout.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Notes", systemImage: "note.text").font(.metricCaption).foregroundStyle(Color.inkSecondary)
                        Text(workout.notes).font(.bodyText).foregroundStyle(Color.ink)
                    }
                    .colorfulCard(.neutral)
                }

                ForEach(workout.exercises) { exercise in
                    let palette = CardPalette.forKey(exercise.muscle)
                    VStack(alignment: .leading, spacing: 8) {
                        AdaptiveStack(alignment: .leading, spacing: 8) {
                            IconTile(systemImage: "dumbbell.fill", color: palette.tileColor, size: 28)
                            Text(exercise.name).font(.sectionTitle).foregroundStyle(Color.ink)
                            Spacer()
                            StatusPill(text: exercise.muscle, symbol: "tag.fill", color: palette.accent)
                        }
                        ForEach(exercise.sets.filter(\.done)) { set in
                            Text("\(set.reps) reps × \(units.weightText(set.kg))")
                                .font(.rowSubtitle)
                                .foregroundStyle(Color.ink)
                        }
                        if let old = previous(exercise.name) {
                            let change = Analytics.volume([exercise]) - Analytics.volume([old])
                            StatusPill(
                                text: "vs prev \(change >= 0 ? "+" : "")\(units.weightText(change))",
                                symbol: change >= 0 ? "arrow.up.right" : "arrow.down.right",
                                color: change >= 0 ? .success : .warning
                            )
                        }
                        if !exercise.notes.isEmpty {
                            Text(exercise.notes).font(.note).foregroundStyle(Color.inkSecondary)
                        }
                    }
                    .colorfulCard(palette)
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .pulseScreen()
        .navigationTitle(workout.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Workout", role: .destructive) {
                context.delete(workout)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("This deletes the workout from PulseFit. Samples already written to Apple Health remain in the Health app.")
        }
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
    @State private var setChecks = 0

    private var health: HealthService { .shared }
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
                Section {
                    Button("Add Exercise", systemImage: "plus.circle.fill") { picking = true }
                        .font(.buttonLabel)
                } footer: {
                    Text(health.writes && health.autoWriteWorkouts
                         ? "Finishing also writes this workout, duration, distance, and calories to Apple Health."
                         : "Saved privately on this iPhone.")
                }
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { confirmDiscard = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish", action: save).disabled(!canSave)
                }
            }
            .safeAreaBar(edge: .bottom) { restBar }
            .sheet(isPresented: $picking) { ExercisePicker { exercises.append($0) } }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) { SavedWorkout.clear(); dismiss() }
            } message: {
                Text("Any unsaved sets and notes from this session will be lost.")
            }
            .interactiveDismissDisabled()
            .sensoryFeedback(.success, trigger: restDone)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: setChecks)
            .task(id: restEnd) {
                guard let end = restEnd else { return }
                try? await Task.sleep(for: .seconds(max(end.timeIntervalSinceNow, 0)))
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.25)) { restEnd = nil }
                restDone += 1
            }
            .onChange(of: snapshot) { _, new in new.store() }
            .onAppear {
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
        Section("Session Details") {
            TextField("Name", text: $name)
            Picker("Type", selection: $kind) { ForEach(Catalog.kinds, id: \.self) { Text($0) } }
            DatePicker("Date", selection: $date, in: ...Date.now)
            LabeledContent("Elapsed Timer") {
                Text(started, style: .timer).font(.rowDetail)
            }
            NumberRow(title: "Duration (blank uses timer)", text: $minutes, unit: "min")
            if isCardio { NumberRow(title: "Distance", text: $distance, unit: "km") }
            NumberRow(title: "Energy (optional)", text: $calories, unit: "kcal")
            TextField("Notes", text: $notes, axis: .vertical)
        }
    }

    private func exerciseSection(_ exercise: Binding<ExerciseLog>) -> some View {
        Section {
            ForEach(exercise.sets) { $set in
                AdaptiveStack(alignment: .leading, spacing: 10) {
                    Stepper("\(set.reps) reps", value: $set.reps, in: 0...200)
                        .font(.rowSubtitle)
                    HStack(spacing: 4) {
                        TextField(
                            units.weight,
                            value: Binding(get: { units.show(kg: set.kg) }, set: { set.kg = units.kg(max($0, 0)) }),
                            format: .number.precision(.fractionLength(0...1))
                        )
                        .keyboardType(.decimalPad)
                        .frame(width: 60)
                        .multilineTextAlignment(.trailing)
                        .font(.rowDetail)
                        Text(units.weight).font(.note).foregroundStyle(Color.inkSecondary)
                    }
                    Button {
                        withAnimation(.spring(duration: 0.3, bounce: 0.45)) {
                            set.done.toggle()
                        }
                        setChecks += 1
                        if set.done { restEnd = Date.now.addingTimeInterval(Double(restSeconds)) }
                    } label: {
                        Image(systemName: set.done ? "checkmark.circle.fill" : "circle")
                            .font(.symbolLarge)
                            .foregroundStyle(set.done ? Color.success : Color.inkSecondary)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 44, height: 44)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(set.done ? "Set completed" : "Mark set done")
                }
            }
            HStack {
                Button("Add Set", systemImage: "plus") {
                    let last = exercise.wrappedValue.sets.last
                    exercise.wrappedValue.sets.append(SetLog(reps: last?.reps ?? 10, kg: last?.kg ?? 0))
                }
                Spacer()
                Button("Remove", role: .destructive) {
                    withAnimation(.smooth(duration: 0.25)) {
                        exercises.removeAll { $0.id == exercise.wrappedValue.id }
                    }
                }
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
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 12) {
                if let restEnd {
                    Label {
                        Text(restEnd, style: .timer).font(.ringNumber)
                    } icon: {
                        Image(systemName: "timer")
                            .foregroundStyle(CardPalette.sunset.tileColor)
                            .symbolEffect(.pulse)
                    }
                    Spacer()
                    Button("Skip") {
                        withAnimation(.smooth(duration: 0.2)) { self.restEnd = nil }
                    }
                    .font(.cardTitle)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(CardPalette.sunset.tileColor, in: .capsule)
                    .buttonStyle(.plain)
                } else {
                    Stepper("Rest \(restSeconds) s", value: $restSeconds, in: 15...600, step: 15)
                        .font(.cardTitle)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func lastLog(_ exercise: String) -> ExerciseLog? {
        history.lazy.compactMap { $0.exercises.first { $0.name == exercise } }.first
    }

    private func save() {
        let elapsed = (Date.now.timeIntervalSince(started) / 60).rounded()
        let dist = distance.number ?? 0
        let kcal = calories.number ?? 0
        let len = minutes.number ?? max(elapsed, 1)
        let workout = Workout(
            date: date,
            name: name.isEmpty ? kind : name,
            kind: kind,
            minutes: len,
            distanceKm: dist,
            calories: kcal,
            notes: notes,
            exercises: exercises
        )
        context.insert(workout)
        if (try? context.save()) != nil { SavedWorkout.clear() }
        let start = workout.date, type = workout.kind
        Task {
            if let uuid = await health.writeWorkout(kind: type, start: start, minutes: len, distanceKm: dist, calories: kcal) {
                workout.externalID = uuid
                try? context.save()
            }
        }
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
                    Section("Custom Exercise") {
                        Picker("Muscle group", selection: $muscle) {
                            ForEach(Catalog.muscles, id: \.self) { Text($0) }
                        }
                        Button("Add “\(search)”") { choose(ExerciseLog(name: search, muscle: muscle)) }
                    }
                }
                Section("Library") {
                    ForEach(results) { info in
                        Button {
                            choose(ExerciseLog(name: info.name, muscle: info.muscle))
                        } label: {
                            HStack(spacing: 12) {
                                IconTile(systemImage: info.atHome ? "house.fill" : "dumbbell.fill", color: CardPalette.forKey(info.muscle).tileColor, size: 28)
                                Text(info.name).font(.rowTitle).foregroundStyle(Color.ink)
                                Spacer()
                                Text(info.muscle).font(.note).foregroundStyle(Color.inkSecondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle("Exercises")
            .closeButton()
        }
    }

    private func choose(_ log: ExerciseLog) {
        pick(log)
        dismiss()
    }
}

struct RoutineEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var routine: Routine
    @State private var picking = false

    var body: some View {
        NavigationStack {
            List {
                Section("Name") {
                    TextField("Routine name", text: $routine.name)
                }
                Section("Exercises") {
                    ForEach(routine.exercises) { exercise in
                        HStack(spacing: 10) {
                            IconTile(systemImage: "dumbbell.fill", color: CardPalette.forKey(exercise.muscle).tileColor, size: 26)
                            Text(exercise.name).font(.rowTitle)
                            Spacer()
                            Text("\(exercise.sets.count) sets").font(.note).foregroundStyle(Color.inkSecondary)
                        }
                    }
                    .onDelete { routine.exercises.remove(atOffsets: $0) }
                    .onMove { routine.exercises.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add Exercise", systemImage: "plus") { picking = true }
                }
            }
            .navigationTitle("Edit Routine")
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $picking) { ExercisePicker { routine.exercises.append($0) } }
        }
    }
}
