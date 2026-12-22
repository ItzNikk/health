import SwiftUI
import SwiftData
import Charts

struct Avatar: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        Text(String(name.first ?? "P").uppercased())
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(Color.onOwnContent)
            .frame(width: size, height: size)
            .background(Color.ownContent, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Exercise photo, or initials for custom exercises.
struct InitialsCircle: View {
    let name: String

    var body: some View {
        Group {
            if let file = Catalog.images[name], let image = UIImage(named: file) {
                Image(uiImage: image).resizable().scaledToFill().background(Color.white)
            } else {
                Text(name.split(separator: " ").prefix(2).compactMap(\.first).map { String($0) }.joined().uppercased())
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.inkSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.elevatedSurface)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

/// Workout posts, newest first, with time, volume and record counts.
struct WorkoutFeed: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }

    /// Exercises per workout that beat every earlier estimated 1RM.
    private var records: [UUID: Int] {
        var best: [String: Double] = [:]
        var result: [UUID: Int] = [:]
        for workout in workouts.reversed() {
            for exercise in workout.exercises {
                let top = Analytics.workingSets(exercise.sets).map { Analytics.oneRepMax(kg: $0.kg, reps: $0.reps) }.max() ?? 0
                if top > (best[exercise.name] ?? 0) + 0.001 {
                    if best[exercise.name] != nil { result[workout.id, default: 0] += 1 }
                    best[exercise.name] = top
                }
            }
        }
        return result
    }

    var body: some View {
        let counts = records
        LazyVStack(spacing: 10) {
            if workouts.isEmpty {
                ContentUnavailableView("No Workouts Yet", systemImage: "dumbbell", description: Text("Start a workout or import your history."))
            }
            ForEach(workouts) { workout in
                NavigationLink {
                    WorkoutDetail(workout: workout)
                } label: {
                    post(workout, records: counts[workout.id] ?? 0)
                }
                .buttonStyle(PressableStyle())
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        context.delete(workout)
                        try? context.save()
                    }
                }
            }
        }
    }

    private func post(_ workout: Workout, records: Int) -> some View {
        let name = profiles.first?.name ?? ""
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Avatar(name: name)
                VStack(alignment: .leading) {
                    Text(name.isEmpty ? "You" : name).font(.subheadline.weight(.semibold))
                    Text(workout.date, format: .relative(presentation: .named))
                        .font(.caption).foregroundStyle(Color.inkSecondary)
                }
            }
            Text(workout.name).font(.headline)
            HStack(spacing: 28) {
                stat("Time", "\(workout.minutes.clean)min")
                stat("Volume", units.weightText(Analytics.volume(workout.exercises)))
                if records > 0 { stat("Records", "🏆 \(records)") }
            }
            Divider()
            ForEach(workout.exercises.prefix(3)) { exercise in
                HStack(spacing: 12) {
                    InitialsCircle(name: exercise.name)
                    Text("\(exercise.sets.filter(\.done).count) sets \(exercise.name)").font(.subheadline)
                }
            }
            if workout.exercises.count > 3 {
                Text("See \(workout.exercises.count - 3) more exercises")
                    .font(.footnote).foregroundStyle(Color.inkSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(Color.ink)
        .colorfulCard(.neutral, cornerRadius: 18, padding: 16)
        .padding(.horizontal, 16)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Color.inkSecondary)
            Text(value).font(.subheadline.monospacedDigit())
        }
    }
}

struct FeedView: View {
    @Environment(Router.self) private var router
    @Query private var profiles: [Profile]
    @Query private var workouts: [Workout]
    @Query private var days: [HealthDay]
    @AppStorage(HomeSection.key) private var sections = HomeSection.standard

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(HomeSection.list(sections)) { section in
                        switch section {
                        case .greeting:
                            let today = days.first { Calendar.current.isDateInToday($0.date) }
                            GreetingHeroCard(name: profiles.first?.name ?? "", streak: Analytics.streak(workouts.map(\.date)),
                                             steps: max(today?.steps ?? 0, Double(StepsService.shared.steps ?? 0)),
                                             stepGoal: profiles.first?.stepGoal ?? 8000,
                                             sleepHours: today?.sleepHours ?? 0)
                                .padding(.horizontal, 16)
                        case .steps: StepsCard().padding(.horizontal, 16)
                        case .week: WeekCard().padding(.horizontal, 16)
                        case .workouts: WorkoutFeed()
                        }
                    }
                }
                .padding(.vertical, 8)
            }
            .pulseScreen()
            .navigationTitle("Home")
            .toolbar {
                NavigationLink { CustomizeHomeView() } label: { Label("Customize", systemImage: "slider.horizontal.3") }
                Button("Coach", systemImage: "sparkles") { router.tab = .coach }
            }
        }
    }
}

struct ProfileView: View {
    @Environment(Router.self) private var router
    @Query private var profiles: [Profile]
    @Query private var workouts: [Workout]
    @State private var metric = "Duration"
    @State private var importing = false

    private var units: Units { Units(metric: profiles.first?.metric ?? true) }

    private var weeks: [(date: Date, value: Double)] {
        let calendar = Calendar.current
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return (0..<13).reversed().map { offset -> (date: Date, value: Double) in
            let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek) ?? thisWeek
            let items = workouts.filter { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start == start }
            let value: Double = switch metric {
            case "Volume": units.show(kg: items.reduce(0) { $0 + Analytics.volume($1.exercises) })
            case "Reps": Double(items.flatMap(\.exercises).flatMap { Analytics.workingSets($0.sets) }.reduce(0) { $0 + $1.reps })
            default: items.reduce(0) { $0 + $1.minutes } / 60
            }
            return (start, value)
        }
    }

    var body: some View {
        let name = profiles.first?.name ?? ""
        let data = weeks
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 16) {
                        Avatar(name: name, size: 76)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name.isEmpty ? "You" : name).font(.headline)
                            Text("Workouts").font(.caption).foregroundStyle(Color.inkSecondary)
                            Text("\(workouts.count)")
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        let last = data.last?.value ?? 0
                        Text(metric == "Duration" ? "\(Int(last.rounded())) hours" : "\(last.clean) \(metric == "Volume" ? units.weight : "reps")")
                            .font(.headline)
                        Text("this week").foregroundStyle(Color.inkSecondary)
                    }
                    Chart(data, id: \.date) {
                        BarMark(x: .value("Week", $0.date, unit: .weekOfYear), y: .value(metric, $0.value))
                            .foregroundStyle(Color.brand)
                    }
                    .frame(height: 160)
                    Picker("Metric", selection: $metric) {
                        ForEach(["Duration", "Volume", "Reps"], id: \.self) { Text($0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text("Dashboard").font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                        NavigationLink { StatisticsView() } label: { tile("Statistics", "chart.line.uptrend.xyaxis") }
                        NavigationLink { ExerciseListView() } label: { tile("Exercises", "dumbbell") }
                        NavigationLink { MeasurementsView() } label: { tile("Measures", "figure") }
                        NavigationLink { CalendarView() } label: { tile("Calendar", "calendar") }
                    }
                    .buttonStyle(PressableStyle())
                    Text("Workouts").font(.headline)
                }
                .padding(16)
                WorkoutFeed()
            }
            .pulseScreen()
            .navigationTitle(name.isEmpty ? "Profile" : name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Import Hevy", systemImage: "square.and.arrow.down") { importing = true }
                NavigationLink { SettingsView(embedded: true) } label: { Label("Settings", systemImage: "gearshape") }
            }
            .sheet(isPresented: $importing) { HevyImportView() }
        }
    }

    private func tile(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.cardTitle)
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .padding(.horizontal, 14)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 0.75))
    }
}

struct ExerciseListView: View {
    @Query(sort: \CustomExercise.name) private var custom: [CustomExercise]
    @State private var search = ""

    var body: some View {
        let names = (custom.map(\.name) + Catalog.exercises.map(\.name)).sorted()
            .filter { search.isEmpty || $0.localizedStandardContains(search) }
        List(names, id: \.self) { name in
            NavigationLink {
                ExerciseDetailView(name: name)
            } label: {
                HStack(spacing: 12) {
                    InitialsCircle(name: name)
                    Text(name)
                }
            }
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .searchable(text: $search, prompt: "Search exercise")
        .pulseScreen()
        .navigationTitle("Exercises")
    }
}

struct CalendarView: View {
    @Query private var profiles: [Profile]
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @State private var day = Date.now

    var body: some View {
        List {
            DatePicker("Day", selection: $day, displayedComponents: .date)
                .datePickerStyle(.graphical)
            let items = workouts.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
            if items.isEmpty { Text("No workouts on this day").foregroundStyle(Color.inkSecondary) }
            ForEach(items) { workout in
                NavigationLink {
                    WorkoutDetail(workout: workout)
                } label: {
                    WorkoutRow(workout: workout, units: Units(metric: profiles.first?.metric ?? true))
                }
            }
        }
        .pulseScreen()
        .navigationTitle("Calendar")
    }
}
