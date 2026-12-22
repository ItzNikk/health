import SwiftUI

struct SetHeader: View {
    let type: ExerciseType
    let units: Units

    var body: some View {
        HStack(spacing: 6) {
            Text("SET").frame(width: 34)
            Text("PREVIOUS").frame(maxWidth: .infinity)
            if type.usesWeight {
                Text((type == .assisted ? "-" : type == .weightedBodyweight ? "+" : "") + units.weight.uppercased()).frame(width: 68)
            }
            if type.usesDistance { Text("M").frame(width: 68) }
            if type.usesReps { Text("REPS").frame(width: 56) }
            if type.usesTime { Text("TIME").frame(width: 64) }
            Image(systemName: "checkmark").frame(width: 34)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(Color.inkSecondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.surface)
    }
}

/// One Hevy-style set line. Tap the set number for type and RPE.
struct SetRow: View {
    @Binding var set: SetLog
    let type: ExerciseType
    let number: Int
    let previous: String
    let isPR: Bool
    let units: Units
    var toggled: () -> Void = {}
    @State private var time = ""

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                Picker("Set type", selection: $set.type) {
                    ForEach(SetType.allCases) { Text($0.label).tag($0) }
                }
                Picker("RPE", selection: $set.rpe) {
                    Text("No RPE").tag(Double?.none)
                    ForEach([6, 7, 7.5, 8, 8.5, 9, 9.5, 10], id: \.self) { (value: Double) in
                        Text("RPE \(value.clean)").tag(Double?.some(value))
                    }
                }
                .pickerStyle(.menu)
            } label: {
                VStack(spacing: 0) {
                    Text(set.type.displayCode(workingIndex: number)).font(.caption.weight(.bold).monospacedDigit())
                    if let rpe = set.rpe { Text("@\(rpe.clean)").font(.system(size: 8)) }
                }
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(set.type.tintColor, in: .rect(cornerRadius: 8))
            }
            .frame(width: 34)

            Text(previous)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Color.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)

            if type.usesWeight {
                field(TextField("0", value: Binding(get: { units.show(kg: set.kg) }, set: { set.kg = units.kg(max($0, 0)) }),
                                format: .number.precision(.fractionLength(0...2))).keyboardType(.decimalPad), 68)
            }
            if type.usesDistance {
                field(TextField("0", value: Binding(get: { set.meters ?? 0 }, set: { set.meters = $0 > 0 ? $0 : nil }),
                                format: .number).keyboardType(.decimalPad), 68)
            }
            if type.usesReps {
                field(TextField("0", value: $set.reps, format: .number).keyboardType(.numberPad), 56)
            }
            if type.usesTime {
                field(TextField("m:ss", text: $time).keyboardType(.numbersAndPunctuation)
                    .onAppear { time = set.seconds?.clock ?? "" }
                    .onChange(of: time) { _, new in set.seconds = parseClock(new) }, 64)
            }

            Button {
                withAnimation(.spring(duration: 0.25, bounce: 0.4)) { set.done.toggle() }
                toggled()
            } label: {
                Image(systemName: isPR ? "trophy.fill" : "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(set.done ? Color.black : Color.inkSecondary)
                    .frame(width: 32, height: 30)
                    .background(set.done ? (isPR ? Color.yellow : Color.success) : Color.elevatedSurface, in: .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .frame(width: 34)
            .accessibilityLabel(set.done ? "Set completed" : "Mark set done")
        }
    }

    private func field(_ content: some View, _ width: CGFloat) -> some View {
        content
            .multilineTextAlignment(.center)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .padding(.vertical, 6)
            .frame(width: width)
            .background(Color.elevatedSurface, in: .rect(cornerRadius: 8))
    }
}

struct WorkoutEditSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    let units: Units
    @State private var name = ""
    @State private var notes = ""
    @State private var date = Date.now
    @State private var minutes = 0.0
    @State private var exercises: [ExerciseLog] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Name", text: $name)
                    TextField("Notes", text: $notes, axis: .vertical)
                    DatePicker("Date", selection: $date, in: ...Date.now)
                    LabeledContent("Minutes") {
                        TextField("0", value: $minutes, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
                ForEach($exercises) { $exercise in
                    Section(exercise.name) {
                        let numbers = workingSetNumbers(for: exercise.sets)
                        ForEach($exercise.sets) { $set in
                            let index = exercise.sets.firstIndex { $0.id == set.id } ?? 0
                            SetRow(set: $set, type: .of(exercise.name), number: numbers[index], previous: "", isPR: false, units: units)
                        }
                        .onDelete { exercise.sets.remove(atOffsets: $0) }
                        Button("Add Set", systemImage: "plus") {
                            var next = exercise.sets.last?.fresh() ?? SetLog()
                            next.done = true
                            exercise.sets.append(next)
                        }
                        Button("Remove Exercise", role: .destructive) { exercises.removeAll { $0.id == exercise.id } }
                    }
                }
            }
            .navigationTitle("Edit Workout")
            .navigationBarTitleDisplayMode(.inline)
            .closeButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        workout.name = name; workout.notes = notes; workout.date = date
                        workout.minutes = minutes; workout.exercises = exercises
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                (name, notes, date, minutes, exercises) = (workout.name, workout.notes, workout.date, workout.minutes, workout.exercises)
            }
        }
    }
}

struct PlateCalculator: View {
    let metric: Bool
    @State private var target = 60.0
    @State private var bar = 0.0

    private var plates: [(Double, Int)] {
        var left = max((target - bar) / 2, 0)
        return (metric ? [25, 20, 15, 10, 5, 2.5, 1.25] : [45, 35, 25, 10, 5, 2.5]).compactMap { plate in
            let count = Int((left + 0.001) / plate)
            left -= Double(count) * plate
            return count > 0 ? (plate, count) : nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                LabeledContent("Target") { TextField("0", value: $target, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                LabeledContent("Bar") { TextField("0", value: $bar, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                Section("Per side") {
                    ForEach(plates, id: \.0) { LabeledContent("\($0.0.clean) \(metric ? "kg" : "lb")", value: "× \($0.1)") }
                }
            }
            .navigationTitle("Plate Calculator")
            .closeButton()
            .onAppear { bar = metric ? 20 : 45; target = metric ? 60 : 135 }
        }
        .presentationDetents([.medium, .large])
    }
}
