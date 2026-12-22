import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @State private var step = 0
    @State private var name = ""
    @State private var sex = "Prefer not to say"
    @State private var birth = Calendar.current.date(byAdding: .year, value: -25, to: .now) ?? .now
    @State private var metric = true
    @State private var height = ""
    @State private var weight = ""
    @State private var goal = ""
    @State private var focus = "Stay fit"
    @State private var activity = "Moderate"
    @State private var equipment = "Full gym"
    @State private var days = 3
    @State private var importing = false
    @State private var message = ""

    private var units: Units { Units(metric: metric) }
    private let titles = ["Welcome", "About you", "Your body", "Your goal", "Optional extras"]

    private var canContinue: Bool {
        switch step {
        case 1: !name.trimmingCharacters(in: .whitespaces).isEmpty
        case 2: heightCm > 80 && heightCm < 260 && weightKg > 25 && weightKg < 400
        case 3: goal.isEmpty || (goalKg > 25 && goalKg < 400)
        default: true
        }
    }
    private var heightCm: Double { units.cm(height.number ?? 0) }
    private var weightKg: Double { units.kg(weight.number ?? 0) }
    private var goalKg: Double { units.kg(goal.number ?? 0) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ProgressView(value: Double(step + 1), total: Double(titles.count))
                }
                page
            }
            .navigationTitle(titles[step])
            .screenStyle()
            .safeAreaInset(edge: .bottom) { buttons }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { restore($0) }
            .animation(.easeOut(duration: 0.18), value: step)
        }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case 0:
            Section {
                Text("Your training, weight and nutrition in one private place. Everything is stored on this iPhone.")
                Button("Restore from a backup", systemImage: "arrow.down.doc") { importing = true }
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
            }
        case 1:
            Section {
                TextField("Your name", text: $name)
                DatePicker("Birth date", selection: $birth, in: ...Date.now, displayedComponents: .date)
                Picker("Sex", selection: $sex) { ForEach(["Female", "Male", "Prefer not to say"], id: \.self) { Text($0) } }
                Picker("Units", selection: $metric) { Text("kg / cm").tag(true); Text("lb / in").tag(false) }
            }
        case 2:
            Section {
                NumberRow(title: "Height", text: $height, unit: units.length)
                NumberRow(title: "Current weight", text: $weight, unit: units.weight)
            } footer: { Text("Needed for your charts. You can change these later.") }
        case 3:
            Section {
                Picker("Main focus", selection: $focus) { ForEach(["Lose fat", "Build muscle", "Get stronger", "Improve endurance", "Stay fit"], id: \.self) { Text($0) } }
                NumberRow(title: "Goal weight (optional)", text: $goal, unit: units.weight)
                Picker("Daily activity", selection: $activity) { ForEach(["Low", "Moderate", "High"], id: \.self) { Text($0) } }
                Picker("Equipment", selection: $equipment) { ForEach(["Full gym", "Dumbbells", "No equipment"], id: \.self) { Text($0) } }
                Stepper("Workouts per week: \(days)", value: $days, in: 1...7)
            }
        default:
            Section("Apple Health") {
                Button("Connect Apple Health", systemImage: "heart.fill") {
                    Task { message = await HealthService.shared.request(HealthCategory.allCases) }
                }
                if !message.isEmpty { Text(message).font(.footnote) }
            }
            Section("AI coach") {
                Text("The coach uses Apple's on-device model when your iPhone supports it. You can add your own AI service later in Coach settings. Nothing is sent anywhere without your consent.")
            }
        }
    }

    private var buttons: some View {
        HStack {
            if step > 0 { Button("Back") { step -= 1; message = "" }.buttonStyle(.glass) }
            Spacer()
            Button(step == titles.count - 1 ? "Start" : "Continue") {
                if step == titles.count - 1 { finish() } else { step += 1; message = "" }
            }
            .buttonStyle(.glassProminent)
            .disabled(!canContinue)
        }
        .controlSize(.large)
        .padding()
    }

    private func restore(_ result: Result<URL, Error>) {
        do {
            let count = try Backup.restore(from: result.get(), into: context)
            message = "Restored \(count) records."
        } catch {
            message = error.localizedDescription
        }
    }

    private func finish() {
        let profile = context.profile()
        profile.name = name
        profile.sex = sex
        profile.birthDate = birth
        profile.metric = metric
        profile.heightCm = heightCm
        profile.goalWeightKg = goalKg
        profile.focus = focus
        profile.activityLevel = activity
        profile.equipment = equipment
        profile.workoutsPerWeek = days
        profile.waterGoalMl = (min(max(weightKg * 35, 1500), 4000) / 100).rounded() * 100
        context.insert(WeightEntry(kg: weightKg, note: "Starting weight"))
        context.insert(MeasurementEntry(type: "Height", value: heightCm))
        profile.onboarded = true
        try? context.save()
    }
}
