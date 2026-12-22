import Foundation
import HealthKit
import Observation
import SwiftData

enum HealthCategory: String, CaseIterable, Identifiable {
    case weight = "Weight", height = "Height", bodyFat = "Body fat", steps = "Steps", distance = "Walking and running distance",
         activeEnergy = "Active energy", restingEnergy = "Resting energy", heartRate = "Heart rate", restingHR = "Resting heart rate",
         sleep = "Sleep", workouts = "Workouts", exercise = "Exercise minutes"
    var id: String { rawValue }
    var type: HKObjectType {
        switch self {
        case .weight: HKQuantityType(.bodyMass)
        case .height: HKQuantityType(.height)
        case .bodyFat: HKQuantityType(.bodyFatPercentage)
        case .steps: HKQuantityType(.stepCount)
        case .distance: HKQuantityType(.distanceWalkingRunning)
        case .activeEnergy: HKQuantityType(.activeEnergyBurned)
        case .restingEnergy: HKQuantityType(.basalEnergyBurned)
        case .heartRate: HKQuantityType(.heartRate)
        case .restingHR: HKQuantityType(.restingHeartRate)
        case .sleep: HKCategoryType(.sleepAnalysis)
        case .workouts: HKObjectType.workoutType()
        case .exercise: HKQuantityType(.appleExerciseTime)
        }
    }
}

@MainActor @Observable
final class HealthService {
    static let shared = HealthService()
    private let store = HKHealthStore()
    var status = "Not synced"
    var syncing = false

    var enabled: Bool { UserDefaults.standard.bool(forKey: "healthEnabled") }
    var writes: Bool { UserDefaults.standard.bool(forKey: "healthWrite") }
    var lastSync: Date? { UserDefaults.standard.object(forKey: "healthLastSync") as? Date }

    /// Returns a message to show. Apple never reveals whether read access was denied.
    func request(_ categories: [HealthCategory]) async -> String {
        guard HKHealthStore.isHealthDataAvailable() else { return "Apple Health is not available on this device." }
        do {
            try await store.requestAuthorization(toShare: [], read: Set(categories.map(\.type)))
            UserDefaults.standard.set(true, forKey: "healthEnabled")
            return "Request completed. If data doesn't appear, check Settings > Health > Data Access."
        } catch {
            return "Apple Health couldn't be enabled. A sideloaded build may be missing the HealthKit permission; everything else still works. (\(error.localizedDescription))"
        }
    }

    func requestWriting() async -> String {
        let types: Set<HKSampleType> = [HKQuantityType(.bodyMass), HKQuantityType(.dietaryWater), HKObjectType.workoutType()]
        do {
            try await store.requestAuthorization(toShare: types, read: [])
            UserDefaults.standard.set(true, forKey: "healthWrite")
            return "Saving to Apple Health is on."
        } catch {
            return error.localizedDescription
        }
    }

    func syncIfEnabled(context: ModelContext) async {
        if enabled { await sync(context: context) }
    }

    func sync(context: ModelContext, days: Int = 90) async {
        guard !syncing, HKHealthStore.isHealthDataAvailable() else { return }
        syncing = true
        defer { syncing = false }
        let calendar = Calendar.current
        guard let start = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: .now)) else { return }
        var failures = 0

        var byDate: [Date: HealthDay] = [:]
        for item in context.all(HealthDay.self) { byDate[item.date] = item }
        func day(_ date: Date) -> HealthDay {
            let key = calendar.startOfDay(for: date)
            if let found = byDate[key] { return found }
            let created = HealthDay(date: key)
            context.insert(created)
            byDate[key] = created
            return created
        }

        let totals: [(HKQuantityTypeIdentifier, HKUnit, ReferenceWritableKeyPath<HealthDay, Double>, HKStatisticsOptions)] = [
            (.stepCount, .count(), \.steps, .cumulativeSum),
            (.distanceWalkingRunning, .meterUnit(with: .kilo), \.distanceKm, .cumulativeSum),
            (.activeEnergyBurned, .kilocalorie(), \.activeKcal, .cumulativeSum),
            (.basalEnergyBurned, .kilocalorie(), \.restingKcal, .cumulativeSum),
            (.appleExerciseTime, .minute(), \.exerciseMin, .cumulativeSum),
            (.heartRate, HKUnit.count().unitDivided(by: .minute()), \.heartRate, .discreteAverage),
            (.restingHeartRate, HKUnit.count().unitDivided(by: .minute()), \.restingHR, .discreteAverage)
        ]
        for (identifier, unit, path, options) in totals {
            let descriptor = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(type: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: start, end: nil)),
                options: options, anchorDate: start, intervalComponents: DateComponents(day: 1))
            do {
                let result = try await descriptor.result(for: store)
                for stats in result.statistics() {
                    let quantity = options == .cumulativeSum ? stats.sumQuantity() : stats.averageQuantity()
                    if let quantity { day(stats.startDate)[keyPath: path] = quantity.doubleValue(for: unit) }
                }
            } catch { failures += 1 }
        }

        // Body samples. externalID (the HealthKit UUID) prevents duplicates.
        let knownWeights = Set(context.all(WeightEntry.self).map(\.externalID))
        let knownMeasures = Set(context.all(MeasurementEntry.self).map(\.externalID))
        for sample in await samples(.bodyMass, start: start) where !knownWeights.contains(sample.uuid.uuidString) && sample.sourceRevision.source.bundleIdentifier != Bundle.main.bundleIdentifier {
            context.insert(WeightEntry(date: sample.startDate, kg: sample.quantity.doubleValue(for: .gramUnit(with: .kilo)), note: "Apple Health", externalID: sample.uuid.uuidString))
        }
        for sample in await samples(.bodyFatPercentage, start: start) where !knownMeasures.contains(sample.uuid.uuidString) {
            context.insert(MeasurementEntry(date: sample.startDate, type: "Body fat", value: sample.quantity.doubleValue(for: .percent()) * 100, externalID: sample.uuid.uuidString))
        }
        for sample in await samples(.height, start: start) where !knownMeasures.contains(sample.uuid.uuidString) {
            context.insert(MeasurementEntry(date: sample.startDate, type: "Height", value: sample.quantity.doubleValue(for: .meterUnit(with: .centi)), externalID: sample.uuid.uuidString))
        }

        do {
            let sleep = try await HKSampleQueryDescriptor(
                predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
            let asleep = HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)
            let intervals = sleep.filter { asleep.contains($0.value) }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            // A night belongs to the day you wake up; after 6 pm counts towards tomorrow.
            let grouped = Dictionary(grouping: intervals) { calendar.startOfDay(for: $0.end.addingTimeInterval(6 * 3600)) }
            for (date, list) in grouped { day(date).sleepHours = Self.unionHours(list) }
        } catch { failures += 1 }

        do {
            let found = try await HKSampleQueryDescriptor(
                predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
            let known = Set(context.all(Workout.self).map(\.externalID))
            for item in found where !known.contains(item.uuid.uuidString) && item.sourceRevision.source.bundleIdentifier != Bundle.main.bundleIdentifier {
                let kind = item.workoutActivityType == .running ? "Running" : item.workoutActivityType == .cycling ? "Cycling" : "Cardio"
                context.insert(Workout(date: item.startDate, name: "\(kind) (Apple Health)", kind: kind, minutes: item.duration / 60, externalID: item.uuid.uuidString))
            }
        } catch { failures += 1 }

        try? context.save()
        UserDefaults.standard.set(Date.now, forKey: "healthLastSync")
        status = failures == 0 ? "Synced" : "Synced with \(failures) item(s) unavailable"
    }

    /// Overlapping samples from watch and phone are counted once.
    nonisolated static func unionHours(_ intervals: [DateInterval]) -> Double {
        var total: TimeInterval = 0
        var end = Date.distantPast
        for item in intervals.sorted(by: { $0.start < $1.start }) where item.end > end {
            total += item.end.timeIntervalSince(max(item.start, end))
            end = item.end
        }
        return total / 3600
    }

    private func samples(_ identifier: HKQuantityTypeIdentifier, start: Date) async -> [HKQuantitySample] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        return (try? await descriptor.result(for: store)) ?? []
    }

    func writeWeight(kg: Double, date: Date) async {
        guard writes else { return }
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg), start: date, end: date)
        do { try await store.save(sample) } catch { status = "Couldn't save weight to Health" }
    }

    func writeWater(ml: Double) async {
        guard writes else { return }
        let sample = HKQuantitySample(type: HKQuantityType(.dietaryWater), quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: ml), start: .now, end: .now)
        do { try await store.save(sample) } catch { status = "Couldn't save water to Health" }
    }

    func writeWorkout(kind: String, start: Date, minutes: Double) async {
        guard writes else { return }
        do { try await Self.save(store: store, kind: kind, start: start, minutes: minutes) } catch { status = "Couldn't save workout to Health" }
    }

    private nonisolated static func save(store: HKHealthStore, kind: String, start: Date, minutes: Double) async throws {
        let config = HKWorkoutConfiguration()
        config.activityType = kind == "Running" ? .running : kind == "Cycling" ? .cycling : kind == "Cardio" ? .mixedCardio : .traditionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        try await builder.beginCollection(at: start)
        try await builder.endCollection(at: start.addingTimeInterval(minutes * 60))
        _ = try await builder.finishWorkout()
    }
}
