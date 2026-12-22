import SwiftUI
import SwiftData

// MARK: - Draft & Atomic Persistence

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

// MARK: - Shared Helpers

private enum SupersetStyle {
    static let colors: [Int: Color] = [
        1: Color(hex: 0x818CF8), // Indigo
        2: Color(hex: 0x34D399), // Emerald
        3: Color(hex: 0xFB7185), // Rose
        4: Color(hex: 0xFBBF24)  // Amber
    ]

    static func color(for group: Int?) -> Color? {
        guard let group else { return nil }
        return colors[group] ?? Color(hex: 0x38BDF8)
    }

    static func label(for group: Int) -> String {
        switch group {
        case 1: "A"
        case 2: "B"
        case 3: "C"
        case 4: "D"
        default: "\(group)"
        }
    }
}

private extension SetType {
    var next: SetType {
        switch self {
        case .warmup: .working
        case .working: .drop
        case .drop: .failure
        case .failure: .warmup
        }
    }

    var tintColor: Color {
        switch self {
        case .warmup: Color(hex: 0xF97316)  // Warm-up orange
        case .working: Color(hex: 0x818CF8) // Working indigo
        case .drop: Color(hex: 0x38BDF8)    // Drop blue
        case .failure: Color(hex: 0xFB7185) // Failure red
        }
    }

    func displayCode(workingIndex: Int) -> String {
        switch self {
        case .warmup: "W"
        case .working: "\(workingIndex)"
        case .drop: "D"
        case .failure: "F"
        }
    }
}

private func workingSetNumbers(for sets: [SetLog]) -> [Int] {
    var count = 0
    return sets.map { set in
        if set.type == .working {
            count += 1
            return count
        }
        return 0
    }
}

private func formatRest(_ seconds: Int) -> String {
    let m = seconds / 60
    let s = seconds % 60
    if m == 0 { return "\(s)s" }
    if s == 0 { return "\(m)m" }
    return "\(m)m \(s)s"
}

private let restPresetOptions = [30, 45, 60, 90, 120, 150, 180, 240, 300]

// MARK: - Train Tab (WorkoutsView)

struct WorkoutsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var profiles: [Profile]
    @Query(sort: [SortDescriptor(\Routine.order), SortDescriptor(\Routine.name)]) private var routines: [Routine]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]

    @State private var draft: WorkoutDraft?
    @State private var editing: Routine?
    @State private var showingImport = false
    @State private var showingReorder = false
    @State private var day = Date.now
    @State private var filterByDay = false
    @State private var confirmDiscardDraft = false
    @State private var savedDraft: SavedWorkout?
    @State private var pulse = false

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var history: [Workout] {
        filterByDay ? workouts.filter { Calendar.current.isDate($0.date, inSameDayAs: day) } : workouts
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if let active = savedDraft {
                        resumeBanner(active)
                            .staggeredAppear(index: 0)
                    }

                    startEmptyCard
                        .staggeredAppear(index: savedDraft == nil ? 0 : 1)

                    routinesCard
                        .staggeredAppear(index: savedDraft == nil ? 1 : 2)

                    historyCard
                        .staggeredAppear(index: savedDraft == nil ? 2 : 3)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .pulseScreen()
            .navigationTitle("Train")
            .fullScreenCover(item: $draft, onDismiss: { savedDraft = SavedWorkout.load() }) {
                WorkoutEditor(routine: $0.routine)
            }
            .sheet(item: $editing) { RoutineEditor(routine: $0) }
            .sheet(isPresented: $showingImport) { HevyImportView() }
            .sheet(isPresented: $showingReorder) { ReorderRoutinesSheet() }
            .confirmationDialog("Discard active workout?", isPresented: $confirmDiscardDraft, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) {
                    SavedWorkout.clear()
                    RestTimerService.shared.skip()
                    withAnimation(.smooth(duration: 0.2)) { savedDraft = nil }
                }
            } message: {
                Text("Any unsaved sets and notes from this in-progress session will be permanently lost.")
            }
            .onAppear {
                savedDraft = SavedWorkout.load()
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
        }
    }

    // MARK: Active Resume Banner

    private func resumeBanner(_ active: SavedWorkout) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let doneCount = active.exercises.reduce(0) { $0 + $1.sets.filter(\.done).count }
        let totalCount = active.exercises.reduce(0) { $0 + $1.sets.count }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.path.ecg")
                    .font(.symbolLarge)
                    .foregroundStyle(Color(hex: 0x34D399))
                    .symbolEffect(.pulse, isActive: pulse && !reduceMotion)
                    .frame(width: 40, height: 40)
                    .background(Color(hex: 0x34D399).opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("IN PROGRESS")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(hex: 0x34D399))
                            .tracking(0.6)
                        Text("·")
                            .foregroundStyle(Color.inkSecondary)
                        Text(active.started, style: .timer)
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Color.ink)
                    }
                    Text(active.name)
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    Text("\(active.exercises.count) exercises · \(doneCount)/\(totalCount) sets done")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                Spacer(minLength: 4)
            }

            HStack(spacing: 10) {
                Button {
                    draft = WorkoutDraft(routine: nil)
                } label: {
                    Label("Resume", systemImage: "play.fill")
                        .font(.buttonLabel)
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: 0x34D399))
                .foregroundStyle(Color(hex: 0x090A0F))

                Button(role: .destructive) {
                    confirmDiscardDraft = true
                } label: {
                    Image(systemName: "trash")
                        .font(.symbol)
                        .frame(width: 44, height: 42)
                }
                .buttonStyle(.bordered)
                .tint(.critical)
                .accessibilityLabel("Discard active workout")
            }
        }
        .padding(16)
        .background(Color.surface, in: shape)
        .overlay(shape.strokeBorder(Color(hex: 0x34D399).opacity(0.45), lineWidth: 1.25))
    }

    // MARK: Start Empty Workout

    private var startEmptyCard: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            AdaptiveStack(alignment: .leading, spacing: 12) {
                IconTile(systemImage: "flame.fill", color: Color(hex: 0xFF7A45), size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Quick Start")
                        .font(.detailTitle)
                        .foregroundStyle(.white)
                    Text("Log sets, RPE, supersets, rest timers, and PRs live.")
                        .font(.cardDetail)
                        .foregroundStyle(Color.white.opacity(0.88))
                }
            }

            Button {
                if savedDraft != nil {
                    confirmDiscardDraft = true
                } else {
                    draft = WorkoutDraft(routine: nil)
                }
            } label: {
                Label("Start Empty Workout", systemImage: "plus.circle.fill")
                    .font(.buttonLabel)
                    .frame(maxWidth: .infinity, minHeight: 46)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(Color(hex: 0x0B0C10))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xEA580C), Color(hex: 0xD946EF).opacity(0.85)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: shape
        )
        .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    // MARK: Routines Card

    private var routinesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                SectionHeading("Routines", symbol: "list.bullet.clipboard.fill", color: CardPalette.indigo.tileColor)
                if routines.count > 1 {
                    Button {
                        showingReorder = true
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.metricCaption)
                            .foregroundStyle(CardPalette.indigo.accent)
                            .frame(width: 32, height: 32)
                            .background(Color.elevatedSurface, in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reorder routines")
                }
                Menu {
                    ForEach(Catalog.templates, id: \.name) { template in
                        Button(template.name) {
                            let nextOrder = (routines.map(\.order).max() ?? -1) + 1
                            let routine = Routine(name: template.name, exercises: Catalog.plan(template.exercises))
                            routine.order = nextOrder
                            context.insert(routine)
                            try? context.save()
                        }
                    }
                } label: {
                    Label("Templates", systemImage: "square.on.square")
                        .font(.metricCaption)
                }
                .buttonStyle(.bordered)
                .tint(CardPalette.indigo.accent)
            }

            if routines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No routines yet")
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                    Text("Build your own split or add a built-in template like Push, Pull, Legs, or Home.")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
                .padding(.vertical, 6)
            } else {
                VStack(spacing: 10) {
                    ForEach(routines) { routine in
                        routineCardRow(routine)
                    }
                }
            }

            Button {
                let nextOrder = (routines.map(\.order).max() ?? -1) + 1
                let routine = Routine(name: "New Routine", exercises: [])
                routine.order = nextOrder
                context.insert(routine)
                try? context.save()
                editing = routine
            } label: {
                Label("New Routine", systemImage: "plus")
                    .font(.buttonLabel)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(CardPalette.indigo.tileColor)
        }
        .colorfulCard(.neutral)
    }

    private func routineCardRow(_ routine: Routine) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                if !dynamicTypeSize.isAccessibilitySize {
                    IconTile(systemImage: "dumbbell.fill", color: CardPalette.indigo.tileColor, size: 32)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(routine.name)
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                    Text(routine.exercises.isEmpty
                         ? "Tap edit to add exercises"
                         : routine.exercises.map(\.name).joined(separator: " · "))
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    if !routine.notes.isEmpty {
                        Text(routine.notes)
                            .font(.caption)
                            .foregroundStyle(Color.inkSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Menu {
                    Button("Start Routine", systemImage: "play.fill") { draft = WorkoutDraft(routine: routine) }
                    Button("Edit Routine", systemImage: "pencil") { editing = routine }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        let copy = Routine(name: routine.name + " copy", exercises: routine.exercises.map { ex in
                            ExerciseLog(
                                name: ex.name,
                                muscle: ex.muscle,
                                notes: ex.notes,
                                sets: ex.sets.map { SetLog(reps: $0.reps, kg: $0.kg, done: false, type: $0.type, rpe: $0.rpe) },
                                supersetGroup: ex.supersetGroup,
                                restSeconds: ex.restSeconds
                            )
                        })
                        copy.order = (routines.map(\.order).max() ?? -1) + 1
                        copy.notes = routine.notes
                        context.insert(copy)
                        try? context.save()
                    }
                    if routines.count > 1 {
                        Button("Reorder Routines", systemImage: "arrow.up.arrow.down") { showingReorder = true }
                    }
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        context.delete(routine)
                        try? context.save()
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.symbol)
                        .foregroundStyle(Color.inkSecondary)
                        .frame(width: 34, height: 34)
                        .background(Color.surface, in: .circle)
                }
                .accessibilityLabel("Options for \(routine.name)")
            }

            Button {
                draft = WorkoutDraft(routine: routine)
            } label: {
                Label("Start Routine", systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.borderedProminent)
            .tint(CardPalette.indigo.tileColor.opacity(0.9))
        }
        .padding(12)
        .background(Color.elevatedSurface, in: shape)
        .overlay(shape.strokeBorder(Color.cardBorder, lineWidth: 0.75))
    }

    // MARK: History Card

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                SectionHeading("History", symbol: "clock.arrow.circlepath", color: CardPalette.mint.tileColor)
                Button {
                    showingImport = true
                } label: {
                    Label("Import Hevy", systemImage: "square.and.arrow.down")
                        .font(.metricCaption)
                }
                .buttonStyle(.bordered)
                .tint(CardPalette.ocean.accent)
            }

            Toggle("Filter by day", isOn: $filterByDay.animation(.smooth(duration: 0.25)))
                .tint(CardPalette.mint.tileColor)
                .font(.rowSubtitle)

            if filterByDay {
                DatePicker("Day", selection: $day, displayedComponents: .date)
                    .datePickerStyle(.graphical)
            }

            if history.isEmpty {
                ContentUnavailableView(
                    filterByDay ? "No Workouts on This Day" : "No Workouts Yet",
                    systemImage: "dumbbell",
                    description: Text(filterByDay
                                      ? "Pick another date or turn off the day filter."
                                      : "Start an empty workout or import your Hevy CSV history.")
                )
            } else {
                ForEach(history) { workout in
                    NavigationLink {
                        WorkoutDetail(workout: workout)
                    } label: {
                        WorkoutRow(workout: workout, units: units)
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

// MARK: - Reorder Routines Sheet

private struct ReorderRoutinesSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\Routine.order), SortDescriptor(\Routine.name)]) private var routines: [Routine]

    var body: some View {
        NavigationStack {
            List {
                ForEach(routines) { routine in
                    HStack(spacing: 12) {
                        IconTile(systemImage: "dumbbell.fill", color: CardPalette.indigo.tileColor, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(routine.name).font(.rowTitle).foregroundStyle(Color.ink)
                            Text("\(routine.exercises.count) exercises").font(.note).foregroundStyle(Color.inkSecondary)
                        }
                    }
                }
                .onMove(perform: move)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .pulseScreen()
            .navigationTitle("Reorder Routines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? context.save()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = routines
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, routine) in reordered.enumerated() {
            routine.order = index
        }
        try? context.save()
    }
}

// MARK: - Workout History Row

struct WorkoutRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let workout: Workout
    var units: Units = Units(metric: true)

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
    private var totalVolume: Double { Analytics.volume(workout.exercises) }
    private var workingSetCount: Int {
        workout.exercises.reduce(0) { $0 + Analytics.workingSets($1.sets).count }
    }

    var body: some View {
        AdaptiveStack(alignment: .leading, spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize {
                IconTile(systemImage: symbol, color: palette.tileColor, size: 36)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(workout.name)
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    if workout.source == "hevy" {
                        StatusPill(text: "Hevy", symbol: "arrow.down.circle.fill", color: Color(hex: 0x38BDF8))
                    } else if !workout.externalID.isEmpty && workout.name.contains("Apple Health") {
                        StatusPill(text: "Health", symbol: "heart.fill", color: .healthAccent)
                    }
                }
                Text(workout.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(Color.inkSecondary)

                HStack(spacing: 12) {
                    metricChip(icon: "timer", text: "\(workout.minutes.clean)m")
                    if totalVolume > 0 {
                        metricChip(icon: "scalemass.fill", text: units.weightText(totalVolume))
                    }
                    if workingSetCount > 0 {
                        metricChip(icon: "checkmark.circle", text: "\(workingSetCount) sets")
                    }
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.inkSecondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 54)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func metricChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(Color.inkSecondary)
            Text(text)
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(Color.inkSecondary)
        }
    }
}

// MARK: - Workout Detail

struct WorkoutDetail: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    let workout: Workout
    @State private var confirmDelete = false

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var earlierWorkouts: [Workout] { workouts.filter { $0.date < workout.date } }
    private var totalWorkingSets: Int {
        workout.exercises.reduce(0) { $0 + Analytics.workingSets($1.sets).count }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                HStack(spacing: 8) {
                    Text(workout.date.formatted(date: .complete, time: .shortened))
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                    Spacer()
                    if workout.source == "hevy" {
                        StatusPill(text: "Imported · Hevy", symbol: "arrow.down.circle.fill", color: Color(hex: 0x38BDF8))
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    StatCard(title: "Duration", value: "\(workout.minutes.clean) min", symbol: "timer", palette: .sunset)
                    StatCard(title: "Volume", value: units.weightText(Analytics.volume(workout.exercises)), symbol: "dumbbell.fill", palette: .indigo)
                    StatCard(title: "Working Sets", value: "\(totalWorkingSets)", symbol: "checkmark.circle.fill", palette: .mint)
                    if workout.distanceKm > 0 {
                        StatCard(title: "Distance", value: "\(workout.distanceKm.clean) km", symbol: "point.topleft.down.curvedto.point.bottomright.up", palette: .ocean)
                    } else if workout.calories > 0 {
                        StatCard(title: "Energy", value: "\(workout.calories.clean) kcal", symbol: "flame.fill", palette: .coral)
                    }
                }

                if !workout.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Notes", systemImage: "note.text")
                            .font(.metricCaption)
                            .foregroundStyle(Color.inkSecondary)
                        Text(workout.notes)
                            .font(.bodyText)
                            .foregroundStyle(Color.ink)
                    }
                    .colorfulCard(.neutral)
                }

                ForEach(workout.exercises) { exercise in
                    exerciseDetailCard(exercise)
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

    private func exerciseDetailCard(_ exercise: ExerciseLog) -> some View {
        let palette = CardPalette.forKey(exercise.muscle)
        let supersetColor = SupersetStyle.color(for: exercise.supersetGroup)
        let completed = exercise.sets.filter(\.done)
        let workingNumbers = workingSetNumbers(for: completed)

        return HStack(spacing: 0) {
            if let barColor = supersetColor {
                RoundedRectangle(cornerRadius: 3)
                    .fill(barColor)
                    .frame(width: 4)
                    .padding(.vertical, 10)
                    .padding(.trailing, 10)
            }

            VStack(alignment: .leading, spacing: 10) {
                AdaptiveStack(alignment: .leading, spacing: 8) {
                    IconTile(systemImage: "dumbbell.fill", color: palette.tileColor, size: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name)
                            .font(.sectionTitle)
                            .foregroundStyle(Color.ink)
                        if let group = exercise.supersetGroup, let color = supersetColor {
                            Text("Superset \(SupersetStyle.label(for: group))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(color)
                        }
                    }
                    Spacer()
                    StatusPill(text: exercise.muscle, symbol: "tag.fill", color: palette.accent)
                }

                if let old = previous(exercise.name) {
                    let change = Analytics.volume([exercise]) - Analytics.volume([old])
                    StatusPill(
                        text: "vs prev \(change >= 0 ? "+" : "")\(units.weightText(change))",
                        symbol: change >= 0 ? "arrow.up.right" : "arrow.down.right",
                        color: change >= 0 ? .success : .warning
                    )
                }

                if completed.isEmpty {
                    Text("No completed sets logged.")
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                } else {
                    VStack(spacing: 6) {
                        ForEach(Array(completed.enumerated()), id: \.element.id) { index, set in
                            let isPR = Analytics.isPR(set: set, exerciseName: exercise.name, history: earlierWorkouts)
                            HStack(spacing: 10) {
                                Text(set.type.displayCode(workingIndex: workingNumbers[index]))
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .frame(width: 26, height: 24)
                                    .background(set.type.tintColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                                Text(units.weightText(set.kg))
                                    .font(.rowDetail)
                                    .foregroundStyle(Color.ink)
                                Text("×")
                                    .foregroundStyle(Color.inkSecondary)
                                Text("\(set.reps) reps")
                                    .font(.rowDetail)
                                    .foregroundStyle(Color.ink)

                                if let rpe = set.rpe {
                                    Text("RPE \(rpe.clean)")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(Color.inkSecondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.elevatedSurface, in: .capsule)
                                }

                                Spacer()

                                if isPR {
                                    StatusPill(text: "PR", symbol: "trophy.fill", color: Color(hex: 0xFBBF24))
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if !exercise.notes.isEmpty {
                    Text(exercise.notes)
                        .font(.note)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
        }
        .colorfulCard(.neutral)
    }

    private func previous(_ name: String) -> ExerciseLog? {
        earlierWorkouts.lazy.compactMap { $0.exercises.first { $0.name == name } }.first
    }
}

// MARK: - Active Workout Logger (WorkoutEditor)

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
    @State private var showSessionDetails = false
    @State private var picking = false
    @State private var confirmDiscard = false
    @State private var defaultRestSeconds = 90
    @State private var setChecks = 0
    @State private var prTrigger = 0

    private var timer: RestTimerService { .shared }
    private var health: HealthService { .shared }
    private var snapshot: SavedWorkout {
        SavedWorkout(name: name, kind: kind, date: date, started: started, minutes: minutes,
                     distance: distance, calories: calories, notes: notes, exercises: exercises)
    }
    private var units: Units { Units(metric: profiles.first?.metric ?? true) }
    private var isCardio: Bool { kind == "Running" || kind == "Cycling" || kind == "Cardio" }
    private var canSave: Bool { exercises.contains { $0.sets.contains(where: \.done) } || (minutes.number ?? 0) > 0 }
    private var liveVolume: Double { Analytics.volume(exercises) }
    private var liveDoneSets: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } }

    var body: some View {
        NavigationStack {
            List {
                summaryHeader
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                ForEach($exercises) { $exercise in
                    exerciseBlock($exercise)
                }

                Section {
                    Button {
                        picking = true
                    } label: {
                        Label("Add Exercise", systemImage: "plus.circle.fill")
                            .font(.buttonLabel)
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(CardPalette.indigo.tileColor)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    Text(health.writes && health.autoWriteWorkouts
                         ? "Finishing saves locally and writes duration, distance, and calories to Apple Health."
                         : "Saved privately on this iPhone.")
                        .font(.caption)
                        .foregroundStyle(Color.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .pulseScreen()
            .navigationTitle(name.isEmpty ? "Workout" : name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { confirmDiscard = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish", action: save)
                        .fontWeight(.bold)
                        .disabled(!canSave)
                }
            }
            .safeAreaInset(edge: .bottom) { restBar }
            .sheet(isPresented: $picking) {
                ExercisePicker { newExercise in
                    var ex = newExercise
                    ex.restSeconds = ex.restSeconds ?? defaultRestSeconds
                    if let last = lastLog(ex.name) {
                        ex.sets = last.sets.map {
                            SetLog(reps: $0.reps, kg: $0.kg, done: false, type: $0.type, rpe: nil)
                        }
                    }
                    exercises.append(ex)
                }
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Workout", role: .destructive) {
                    SavedWorkout.clear()
                    timer.skip()
                    dismiss()
                }
            } message: {
                Text("Any unsaved sets and notes from this session will be lost.")
            }
            .interactiveDismissDisabled()
            .sensoryFeedback(.impact(flexibility: .soft), trigger: setChecks)
            .sensoryFeedback(.success, trigger: prTrigger)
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
                    copy.restSeconds = copy.restSeconds ?? defaultRestSeconds
                    if let last = lastLog(planned.name) {
                        copy.sets = last.sets.map {
                            SetLog(reps: $0.reps, kg: $0.kg, done: false, type: $0.type, rpe: nil)
                        }
                    } else {
                        copy.sets = copy.sets.map {
                            SetLog(reps: $0.reps, kg: $0.kg, done: false, type: $0.type, rpe: nil)
                        }
                    }
                    return copy
                }
            }
        }
    }

    // MARK: Session Summary Header

    private var summaryHeader: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DURATION")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.inkSecondary)
                    Text(started, style: .timer)
                        .font(.ringNumber)
                        .foregroundStyle(Color.ink)
                }
                Spacer()
                VStack(alignment: .center, spacing: 2) {
                    Text("VOLUME")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.inkSecondary)
                    Text(units.weightText(liveVolume))
                        .font(.ringNumber)
                        .foregroundStyle(Color.ink)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("SETS")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.inkSecondary)
                    Text("\(liveDoneSets)")
                        .font(.ringNumber)
                        .foregroundStyle(Color(hex: 0x34D399))
                }
            }

            DisclosureGroup("Session Details", isExpanded: $showSessionDetails) {
                VStack(spacing: 10) {
                    TextField("Workout name", text: $name)
                        .padding(10)
                        .fieldBackground(cornerRadius: 10)
                    Picker("Type", selection: $kind) {
                        ForEach(Catalog.kinds, id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DatePicker("Date", selection: $date, in: ...Date.now)
                    NumberRow(title: "Duration override", text: $minutes, unit: "min")
                    if isCardio {
                        NumberRow(title: "Distance", text: $distance, unit: "km")
                    }
                    NumberRow(title: "Calories", text: $calories, unit: "kcal")
                    TextField("Workout notes", text: $notes, axis: .vertical)
                        .padding(10)
                        .fieldBackground(cornerRadius: 10)
                }
                .padding(.top, 8)
            }
            .font(.caption.weight(.semibold))
            .tint(Color.inkSecondary)
        }
        .padding(14)
        .background(Color.surface, in: shape)
        .overlay(shape.strokeBorder(Color.cardBorder, lineWidth: 1))
    }

    // MARK: Exercise Block (Hevy Set Table)

    private func exerciseBlock(_ exercise: Binding<ExerciseLog>) -> some View {
        let exValue = exercise.wrappedValue
        let prevExercise = lastLog(exValue.name)
        let workingNums = workingSetNumbers(for: exValue.sets)
        let supersetColor = SupersetStyle.color(for: exValue.supersetGroup)
        let restForExercise = exValue.restSeconds ?? defaultRestSeconds
        let suggestion = Analytics.overloadSuggestion(last: prevExercise?.sets ?? [])

        return Section {
            // Table Header
            HStack(spacing: 6) {
                Text("SET")
                    .frame(width: 34, alignment: .center)
                Text("PREV")
                    .frame(maxWidth: .infinity, alignment: .center)
                Text(units.weight.uppercased())
                    .frame(width: 72, alignment: .center)
                Text("REPS")
                    .frame(width: 58, alignment: .center)
                Image(systemName: "checkmark")
                    .frame(width: 34, alignment: .center)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.inkSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.surface)
            .overlay(alignment: .leading) {
                if let bar = supersetColor {
                    Rectangle().fill(bar).frame(width: 4)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            // Set Rows with Swipe-to-Delete
            ForEach(exercise.sets) { $set in
                let index = exValue.sets.firstIndex(where: { $0.id == set.id }) ?? 0
                let prevText = previousSetText(prevExercise, index: index)
                let isPR = set.done && Analytics.isPR(set: set, exerciseName: exValue.name, history: history)
                let rowSetID = set.id

                HStack(spacing: 6) {
                    // Tappable Set Type badge
                    Button {
                        withAnimation(.snappy(duration: 0.18)) {
                            set.type = set.type.next
                        }
                        setChecks += 1
                    } label: {
                        Text(set.type.displayCode(workingIndex: workingNums[index]))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(set.type.tintColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 34)
                    .accessibilityLabel("Set type \(set.type.label), tap to change")

                    // Previous session value
                    Text(prevText)
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .center)

                    // Weight input
                    TextField(
                        "0",
                        value: Binding(
                            get: { units.show(kg: set.kg) },
                            set: { set.kg = units.kg(max($0, 0)) }
                        ),
                        format: .number.precision(.fractionLength(0...1))
                    )
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .padding(.vertical, 6)
                    .frame(width: 72)
                    .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    // Reps input
                    TextField("0", value: $set.reps, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .padding(.vertical, 6)
                        .frame(width: 58)
                        .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    // Done checkmark
                    Button {
                        withAnimation(.spring(duration: 0.25, bounce: 0.4)) {
                            set.done.toggle()
                        }
                        if set.done {
                            if Analytics.isPR(set: set, exerciseName: exValue.name, history: history) {
                                prTrigger += 1
                            } else {
                                setChecks += 1
                            }
                            timer.start(
                                seconds: restForExercise,
                                exerciseName: exValue.name,
                                workoutName: name.isEmpty ? "Workout" : name
                            )
                        } else {
                            setChecks += 1
                        }
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(set.done ? (isPR ? Color(hex: 0xFBBF24) : Color(hex: 0x34D399)) : Color.elevatedSurface)
                            Image(systemName: set.done ? (isPR ? "trophy.fill" : "checkmark") : "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(set.done ? Color(hex: 0x090A0F) : Color.inkSecondary)
                        }
                        .frame(width: 32, height: 30)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 34)
                    .accessibilityLabel(set.done ? (isPR ? "Personal record completed" : "Set completed") : "Mark set done")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    set.done
                        ? (isPR ? Color(hex: 0xFBBF24).opacity(0.10) : Color(hex: 0x34D399).opacity(0.10))
                        : Color.surface
                )
                .overlay(alignment: .leading) {
                    if let bar = supersetColor {
                        Rectangle().fill(bar).frame(width: 4)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        withAnimation(.smooth(duration: 0.2)) {
                            exercise.wrappedValue.sets.removeAll { $0.id == rowSetID }
                        }
                    }
                }
            }

            // Footer: Notes + Add Set
            VStack(alignment: .leading, spacing: 8) {
                TextField("Add exercise notes...", text: exercise.notes)
                    .font(.caption)
                    .foregroundStyle(Color.inkSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                Button {
                    let last = exercise.wrappedValue.sets.last
                    withAnimation(.snappy(duration: 0.2)) {
                        exercise.wrappedValue.sets.append(
                            SetLog(reps: last?.reps ?? 10, kg: last?.kg ?? 0, done: false, type: .working)
                        )
                    }
                } label: {
                    Label("Add Set", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(Color.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.ink)
            }
            .padding(12)
            .background(Color.surface)
            .overlay(alignment: .leading) {
                if let bar = supersetColor {
                    Rectangle().fill(bar).frame(width: 4)
                }
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 14, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        } header: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(exValue.name)
                                .font(.sectionTitle)
                                .foregroundStyle(Color.ink)
                            if let group = exValue.supersetGroup, let color = supersetColor {
                                Text("SS \(SupersetStyle.label(for: group))")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(color, in: .capsule)
                            }
                        }
                        HStack(spacing: 8) {
                            Text(exValue.muscle)
                                .font(.caption)
                                .foregroundStyle(Color.inkSecondary)
                            Label(formatRest(restForExercise), systemImage: "timer")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(CardPalette.sunset.accent)
                        }
                    }

                    Spacer()

                    Menu {
                        Menu("Rest Timer (\(formatRest(restForExercise)))", systemImage: "timer") {
                            ForEach(restPresetOptions, id: \.self) { secs in
                                Button {
                                    exercise.wrappedValue.restSeconds = secs
                                } label: {
                                    if restForExercise == secs {
                                        Label(formatRest(secs), systemImage: "checkmark")
                                    } else {
                                        Text(formatRest(secs))
                                    }
                                }
                            }
                        }

                        Menu("Superset Group", systemImage: "link") {
                            Button("None") { exercise.wrappedValue.supersetGroup = nil }
                            ForEach(1...3, id: \.self) { group in
                                Button {
                                    exercise.wrappedValue.supersetGroup = group
                                } label: {
                                    let label = "Group \(SupersetStyle.label(for: group))"
                                    if exValue.supersetGroup == group {
                                        Label(label, systemImage: "checkmark")
                                    } else {
                                        Text(label)
                                    }
                                }
                            }
                        }

                        Divider()

                        Button("Remove Exercise", systemImage: "trash", role: .destructive) {
                            withAnimation(.smooth(duration: 0.2)) {
                                exercises.removeAll { $0.id == exValue.id }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.symbolLarge)
                            .foregroundStyle(Color.inkSecondary)
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Options for \(exValue.name)")
                }

                if prevExercise != nil && !suggestion.isEmpty {
                    Label(suggestion, systemImage: "sparkles")
                        .font(.caption)
                        .foregroundStyle(Color(hex: 0x34D399))
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface)
            .overlay(alignment: .leading) {
                if let bar = supersetColor {
                    Rectangle().fill(bar).frame(width: 4)
                }
            }
            .textCase(nil)
            .listRowInsets(EdgeInsets())
        }
    }

    // MARK: Floating Liquid Glass Rest Timer Bar

    private var restBar: some View {
        GlassEffectContainer(spacing: 10) {
            if let endTime = timer.endTime {
                VStack(spacing: 6) {
                    HStack(spacing: 10) {
                        Button("-15s") { timer.adjust(by: -15) }
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.elevatedSurface.opacity(0.9), in: .capsule)
                            .buttonStyle(.plain)

                        Spacer(minLength: 4)

                        VStack(spacing: 1) {
                            if !timer.exerciseName.isEmpty {
                                Text(timer.exerciseName)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.inkSecondary)
                                    .lineLimit(1)
                            }
                            Text(endTime, style: .timer)
                                .font(.ringNumber)
                                .foregroundStyle(CardPalette.sunset.accent)
                        }

                        Spacer(minLength: 4)

                        Button("+15s") { timer.adjust(by: 15) }
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.elevatedSurface.opacity(0.9), in: .capsule)
                            .buttonStyle(.plain)

                        Button("Skip") { timer.skip() }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(CardPalette.sunset.tileColor, in: .capsule)
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular.interactive(), in: .capsule)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "timer")
                        .font(.symbol)
                        .foregroundStyle(CardPalette.sunset.accent)
                    Text("Default Rest \(formatRest(defaultRestSeconds))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.ink)
                    Spacer()
                    Stepper("", value: $defaultRestSeconds, in: 15...600, step: 15)
                        .labelsHidden()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    // MARK: Helpers & Save

    private func lastLog(_ exercise: String) -> ExerciseLog? {
        history.lazy.compactMap { $0.exercises.first { $0.name == exercise } }.first
    }

    private func previousSetText(_ previous: ExerciseLog?, index: Int) -> String {
        guard let previous, index < previous.sets.count else { return "—" }
        let set = previous.sets[index]
        guard set.kg > 0 || set.reps > 0 else { return "—" }
        return "\(units.show(kg: set.kg).clean)×\(set.reps)"
    }

    private func save() {
        timer.skip()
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
        workout.source = "pulsefit"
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

// MARK: - Routine Editor

struct RoutineEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var routine: Routine
    @State private var picking = false

    var body: some View {
        NavigationStack {
            List {
                Section("Routine Details") {
                    TextField("Routine name", text: $routine.name)
                    TextField("Notes (optional)", text: $routine.notes, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section("Exercises") {
                    if routine.exercises.isEmpty {
                        Text("No exercises yet. Tap Add Exercise below.")
                            .font(.note)
                            .foregroundStyle(Color.inkSecondary)
                    } else {
                        ForEach($routine.exercises) { $exercise in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 10) {
                                    IconTile(
                                        systemImage: "dumbbell.fill",
                                        color: CardPalette.forKey(exercise.muscle).tileColor,
                                        size: 28
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(exercise.name)
                                            .font(.rowTitle)
                                            .foregroundStyle(Color.ink)
                                        Text(exercise.muscle)
                                            .font(.caption)
                                            .foregroundStyle(Color.inkSecondary)
                                    }
                                    Spacer()
                                }

                                HStack(spacing: 12) {
                                    Stepper(
                                        "\(exercise.sets.count) sets",
                                        value: Binding(
                                            get: { exercise.sets.count },
                                            set: { newCount in
                                                if newCount > exercise.sets.count {
                                                    let template = exercise.sets.last ?? SetLog()
                                                    while exercise.sets.count < newCount {
                                                        exercise.sets.append(SetLog(reps: template.reps, kg: template.kg, done: false, type: .working))
                                                    }
                                                } else if newCount < exercise.sets.count && newCount >= 1 {
                                                    exercise.sets = Array(exercise.sets.prefix(newCount))
                                                }
                                            }
                                        ),
                                        in: 1...12
                                    )
                                    .font(.caption.weight(.semibold).monospacedDigit())

                                    Menu {
                                        ForEach(restPresetOptions, id: \.self) { secs in
                                            Button(formatRest(secs)) {
                                                exercise.restSeconds = secs
                                            }
                                        }
                                    } label: {
                                        Label(formatRest(exercise.restSeconds ?? 90), systemImage: "timer")
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Color.elevatedSurface, in: .capsule)
                                    }
                                    .foregroundStyle(CardPalette.sunset.accent)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .onDelete { routine.exercises.remove(atOffsets: $0) }
                        .onMove { routine.exercises.move(fromOffsets: $0, toOffset: $1) }
                    }

                    Button {
                        picking = true
                    } label: {
                        Label("Add Exercise", systemImage: "plus.circle.fill")
                            .font(.buttonLabel)
                    }
                    .tint(CardPalette.indigo.accent)
                }
            }
            .scrollContentBackground(.hidden)
            .pulseScreen()
            .navigationTitle("Edit Routine")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? context.save()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $picking) {
                ExercisePicker { routine.exercises.append($0) }
            }
        }
    }
}
