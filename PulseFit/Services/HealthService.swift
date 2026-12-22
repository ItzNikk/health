import Foundation
import HealthKit
import Observation
import SwiftData
import SwiftUI

enum HealthCategory: String, CaseIterable, Identifiable, Sendable {
    case steps = "Steps"
    case distance = "Walking & running distance"
    case activeEnergy = "Active energy"
    case restingEnergy = "Resting energy"
    case exercise = "Exercise minutes"
    case standTime = "Stand minutes"
    case flights = "Flights climbed"
    case sleep = "Sleep"
    case heartRate = "Heart rate"
    case restingHR = "Resting heart rate"
    case hrv = "Heart rate variability"
    case weight = "Weight"
    case height = "Height"
    case bodyFat = "Body fat"
    case muscleMass = "Lean body mass"
    case water = "Water"
    case dietaryEnergy = "Dietary calories"
    case dietaryProtein = "Protein"
    case dietaryCarbs = "Carbs"
    case dietaryFat = "Fat"
    case workouts = "Workouts"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .steps: "figure.walk"
        case .distance: "point.topleft.down.curvedto.point.bottomright.up"
        case .activeEnergy: "flame.fill"
        case .restingEnergy: "bolt.heart.fill"
        case .exercise: "timer"
        case .standTime: "figure.stand"
        case .flights: "stairs"
        case .sleep: "bed.double.fill"
        case .heartRate: "heart.fill"
        case .restingHR: "waveform.path.ecg"
        case .hrv: "waveform.path"
        case .weight: "scalemass.fill"
        case .height: "ruler.fill"
        case .bodyFat: "percent"
        case .muscleMass: "figure.strengthtraining.traditional"
        case .water: "drop.fill"
        case .dietaryEnergy: "fork.knife"
        case .dietaryProtein: "fish.fill"
        case .dietaryCarbs: "leaf.fill"
        case .dietaryFat: "circle.hexagongrid.fill"
        case .workouts: "figure.run"
        }
    }

    var palette: CardPalette {
        switch self {
        case .steps, .exercise: .mint
        case .distance, .water: .ocean
        case .activeEnergy, .restingEnergy: .sunset
        case .standTime, .flights: .solar
        case .sleep, .hrv: .lavender
        case .heartRate, .restingHR: .health
        case .weight, .muscleMass: .indigo
        case .height, .bodyFat: .berry
        case .dietaryEnergy, .dietaryProtein, .dietaryCarbs, .dietaryFat: .coral
        case .workouts: .sunset
        }
    }

    var objectType: HKObjectType {
        switch self {
        case .steps: HKQuantityType(.stepCount)
        case .distance: HKQuantityType(.distanceWalkingRunning)
        case .activeEnergy: HKQuantityType(.activeEnergyBurned)
        case .restingEnergy: HKQuantityType(.basalEnergyBurned)
        case .exercise: HKQuantityType(.appleExerciseTime)
        case .standTime: HKQuantityType(.appleStandTime)
        case .flights: HKQuantityType(.flightsClimbed)
        case .sleep: HKCategoryType(.sleepAnalysis)
        case .heartRate: HKQuantityType(.heartRate)
        case .restingHR: HKQuantityType(.restingHeartRate)
        case .hrv: HKQuantityType(.heartRateVariabilitySDNN)
        case .weight: HKQuantityType(.bodyMass)
        case .height: HKQuantityType(.height)
        case .bodyFat: HKQuantityType(.bodyFatPercentage)
        case .muscleMass: HKQuantityType(.leanBodyMass)
        case .water: HKQuantityType(.dietaryWater)
        case .dietaryEnergy: HKQuantityType(.dietaryEnergyConsumed)
        case .dietaryProtein: HKQuantityType(.dietaryProtein)
        case .dietaryCarbs: HKQuantityType(.dietaryCarbohydrates)
        case .dietaryFat: HKQuantityType(.dietaryFatTotal)
        case .workouts: HKObjectType.workoutType()
        }
    }

    var sampleType: HKSampleType? {
        switch self {
        case .weight: HKQuantityType(.bodyMass)
        case .height: HKQuantityType(.height)
        case .bodyFat: HKQuantityType(.bodyFatPercentage)
        case .muscleMass: HKQuantityType(.leanBodyMass)
        case .water: HKQuantityType(.dietaryWater)
        case .dietaryEnergy: HKQuantityType(.dietaryEnergyConsumed)
        case .dietaryProtein: HKQuantityType(.dietaryProtein)
        case .dietaryCarbs: HKQuantityType(.dietaryCarbohydrates)
        case .dietaryFat: HKQuantityType(.dietaryFatTotal)
        case .workouts: HKObjectType.workoutType()
        case .distance: HKQuantityType(.distanceWalkingRunning)
        case .activeEnergy: HKQuantityType(.activeEnergyBurned)
        default: nil
        }
    }

    var canWrite: Bool { sampleType != nil }

    static var readTypes: Set<HKObjectType> {
        var set = Set(allCases.map(\.objectType))
        set.insert(HKQuantityType(.distanceCycling))
        return set
    }

    static var writeTypes: Set<HKSampleType> {
        var set = Set(allCases.compactMap(\.sampleType))
        set.insert(HKQuantityType(.distanceCycling))
        return set
    }

    static var writableCases: [HealthCategory] {
        [
            .weight, .height, .bodyFat, .muscleMass,
            .water, .dietaryEnergy, .dietaryProtein, .dietaryCarbs, .dietaryFat,
            .workouts, .activeEnergy, .distance
        ]
    }
}

enum HealthWriteAccess: Equatable, Sendable {
    case authorized, denied, notDetermined, unavailable

    var label: String {
        switch self {
        case .authorized: "Allowed"
        case .denied: "Denied"
        case .notDetermined: "Not set"
        case .unavailable: "Unavailable"
        }
    }

    var symbol: String {
        switch self {
        case .authorized: "checkmark.circle.fill"
        case .denied: "xmark.circle.fill"
        case .notDetermined: "circle.dashed"
        case .unavailable: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .authorized: .success
        case .denied: .critical
        case .notDetermined: .warning
        case .unavailable: .inkSecondary
        }
    }
}

struct HealthExtraDay: Codable, Equatable, Sendable {
    var flights: Double = 0
    var standMinutes: Double = 0
    var hrvMs: Double = 0
    var waterMl: Double = 0
    var dietaryKcal: Double = 0
    var proteinG: Double = 0
    var carbsG: Double = 0
    var fatG: Double = 0
}

struct HealthActivityEvent: Codable, Identifiable, Equatable, Sendable {
    enum Direction: String, Codable, Sendable { case read, write, info }
    var id = UUID()
    var date = Date.now
    var direction: Direction
    var message: String
}

/// Persisted outside SwiftData so SchemaV1 and existing backups stay 100% unchanged.
struct HealthExtrasCache: Codable, Sendable {
    var days: [String: HealthExtraDay] = [:]
    var importedWaterUUIDs: Set<String> = []
    var importedFoodUUIDs: Set<String> = []
    var events: [HealthActivityEvent] = []
    var lastWriteDate: Date?
    var lastWriteSummary: String = ""

    nonisolated static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "health-extras.json")
    }

    static func load() -> HealthExtrasCache {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(HealthExtrasCache.self, from: data) else {
            return HealthExtrasCache()
        }
        return decoded
    }

    func save() {
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
    }
}

private enum HealthWriteError: LocalizedError {
    case unavailable
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable: "Apple Health is not available on this device."
        case .failed(let message): message
        }
    }
}

@MainActor @Observable
final class HealthService {
    static let shared = HealthService()

    private let store = HKHealthStore()
    var status = "Not connected"
    var syncing = false
    var cache = HealthExtrasCache.load()
    var lastReadCount = 0
    var lastWriteBanner = ""

    private init() {
        if enabled {
            status = lastSync == nil ? "Connected · ready to sync" : "Synced"
        }
    }

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: "healthEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "healthEnabled") }
    }

    var writes: Bool {
        get { UserDefaults.standard.bool(forKey: "healthWrite") }
        set { UserDefaults.standard.set(newValue, forKey: "healthWrite") }
    }

    var lastSync: Date? {
        UserDefaults.standard.object(forKey: "healthLastSync") as? Date
    }

    // Granular auto-write toggles (default true once writing is enabled).
    var autoWriteWeight: Bool {
        get { UserDefaults.standard.object(forKey: "hw_weight") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hw_weight") }
    }
    var autoWriteMeasurements: Bool {
        get { UserDefaults.standard.object(forKey: "hw_measurements") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hw_measurements") }
    }
    var autoWriteWater: Bool {
        get { UserDefaults.standard.object(forKey: "hw_water") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hw_water") }
    }
    var autoWriteNutrition: Bool {
        get { UserDefaults.standard.object(forKey: "hw_nutrition") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hw_nutrition") }
    }
    var autoWriteWorkouts: Bool {
        get { UserDefaults.standard.object(forKey: "hw_workouts") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hw_workouts") }
    }

    var todayExtras: HealthExtraDay {
        cache.days[HealthExtrasCache.dayKey(.now)] ?? HealthExtraDay()
    }

    func extras(for date: Date) -> HealthExtraDay {
        cache.days[HealthExtrasCache.dayKey(date)] ?? HealthExtraDay()
    }

    func writeAccess(for category: HealthCategory) -> HealthWriteAccess {
        guard isAvailable else { return .unavailable }
        guard let sampleType = category.sampleType else { return .unavailable }
        switch store.authorizationStatus(for: sampleType) {
        case .sharingAuthorized: return .authorized
        case .sharingDenied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    var authorizedWriteCount: Int {
        HealthCategory.writableCases.filter { writeAccess(for: $0) == .authorized }.count
    }

    /// One-tap connection requesting both read and write access together.
    func connectAll() async -> String {
        guard isAvailable else { return "Apple Health is not available on this device." }
        do {
            try await store.requestAuthorization(toShare: HealthCategory.writeTypes, read: HealthCategory.readTypes)
            enabled = true
            writes = true
            record(.info, "Connected Apple Health (read & write)")
            status = "Connected · ready to sync"
            return "Apple Health connected. If a metric stays empty, check Settings > Health > Data Access."
        } catch {
            status = "Unavailable on this install"
            record(.info, "Connection failed: \(error.localizedDescription)")
            return "Apple Health couldn't be enabled. A sideloaded build with a free Apple ID may be missing the HealthKit entitlement; everything else still works. (\(error.localizedDescription))"
        }
    }

    /// Apple never reveals whether read access was denied.
    func request(_ categories: [HealthCategory]) async -> String {
        guard isAvailable else { return "Apple Health is not available on this device." }
        do {
            try await store.requestAuthorization(toShare: [], read: Set(categories.map(\.objectType)))
            enabled = true
            record(.info, "Updated read access (\(categories.count) item(s))")
            return "Read access updated. If data doesn't appear, check Settings > Health > Data Access."
        } catch {
            return "Apple Health couldn't be enabled. A sideloaded build may be missing the HealthKit permission; everything else still works. (\(error.localizedDescription))"
        }
    }

    func requestWriting(_ categories: [HealthCategory] = HealthCategory.writableCases) async -> String {
        guard isAvailable else { return "Apple Health is not available on this device." }
        let types = Set(categories.compactMap(\.sampleType))
        do {
            try await store.requestAuthorization(toShare: types, read: [])
            writes = true
            record(.info, "Updated write access (\(types.count) item(s))")
            return "Saving to Apple Health is ready. \(authorizedWriteCount) of \(HealthCategory.writableCases.count) write types allowed."
        } catch {
            return "Couldn't enable Apple Health writing. (\(error.localizedDescription))"
        }
    }

    func syncIfEnabled(context: ModelContext) async {
        if enabled { await sync(context: context) }
    }

    func sync(context: ModelContext, days: Int = 90) async {
        guard !syncing, isAvailable else { return }
        syncing = true
        defer { syncing = false }

        let calendar = Calendar.current
        guard let start = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: .now)) else { return }
        let selfBundleID = Bundle.main.bundleIdentifier
        var failures = 0
        var importedSamples = 0

        var byDate: [Date: HealthDay] = [:]
        for item in context.all(HealthDay.self) {
            byDate[calendar.startOfDay(for: item.date)] = item
        }
        func day(_ date: Date) -> HealthDay {
            let key = calendar.startOfDay(for: date)
            if let found = byDate[key] { return found }
            let created = HealthDay(date: key)
            context.insert(created)
            byDate[key] = created
            return created
        }

        let coreTotals: [(HKQuantityTypeIdentifier, HKUnit, ReferenceWritableKeyPath<HealthDay, Double>, HKStatisticsOptions)] = [
            (.stepCount, .count(), \.steps, .cumulativeSum),
            (.distanceWalkingRunning, .meterUnit(with: .kilo), \.distanceKm, .cumulativeSum),
            (.activeEnergyBurned, .kilocalorie(), \.activeKcal, .cumulativeSum),
            (.basalEnergyBurned, .kilocalorie(), \.restingKcal, .cumulativeSum),
            (.appleExerciseTime, .minute(), \.exerciseMin, .cumulativeSum),
            (.heartRate, HKUnit.count().unitDivided(by: .minute()), \.heartRate, .discreteAverage),
            (.restingHeartRate, HKUnit.count().unitDivided(by: .minute()), \.restingHR, .discreteAverage)
        ]

        for (identifier, unit, path, options) in coreTotals {
            let descriptor = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(
                    type: HKQuantityType(identifier),
                    predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
                ),
                options: options,
                anchorDate: start,
                intervalComponents: DateComponents(day: 1)
            )
            do {
                let result = try await descriptor.result(for: store)
                for stats in result.statistics() {
                    let quantity = options == .cumulativeSum ? stats.sumQuantity() : stats.averageQuantity()
                    if let quantity {
                        day(stats.startDate)[keyPath: path] = quantity.doubleValue(for: unit)
                        importedSamples += 1
                    }
                }
            } catch { failures += 1 }
        }

        // Extended daily metrics stored outside SchemaV1.
        let extraTotals: [(HKQuantityTypeIdentifier, HKUnit, WritableKeyPath<HealthExtraDay, Double>, HKStatisticsOptions)] = [
            (.flightsClimbed, .count(), \.flights, .cumulativeSum),
            (.appleStandTime, .minute(), \.standMinutes, .cumulativeSum),
            (.heartRateVariabilitySDNN, .secondUnit(with: .milli), \.hrvMs, .discreteAverage),
            (.dietaryWater, .literUnit(with: .milli), \.waterMl, .cumulativeSum),
            (.dietaryEnergyConsumed, .kilocalorie(), \.dietaryKcal, .cumulativeSum),
            (.dietaryProtein, .gram(), \.proteinG, .cumulativeSum),
            (.dietaryCarbohydrates, .gram(), \.carbsG, .cumulativeSum),
            (.dietaryFatTotal, .gram(), \.fatG, .cumulativeSum)
        ]

        for (identifier, unit, path, options) in extraTotals {
            let descriptor = HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(
                    type: HKQuantityType(identifier),
                    predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
                ),
                options: options,
                anchorDate: start,
                intervalComponents: DateComponents(day: 1)
            )
            do {
                let result = try await descriptor.result(for: store)
                for stats in result.statistics() {
                    let quantity = options == .cumulativeSum ? stats.sumQuantity() : stats.averageQuantity()
                    if let quantity {
                        let key = HealthExtrasCache.dayKey(stats.startDate, calendar: calendar)
                        var existing = cache.days[key] ?? HealthExtraDay()
                        existing[keyPath: path] = quantity.doubleValue(for: unit)
                        cache.days[key] = existing
                    }
                }
            } catch { failures += 1 }
        }

        // Body samples: externalID prevents duplicates; skip samples written by PulseFit itself.
        var knownWeights = Set(context.all(WeightEntry.self).map(\.externalID))
        var knownMeasures = Set(context.all(MeasurementEntry.self).map(\.externalID))

        for sample in await samples(.bodyMass, start: start)
        where sample.sourceRevision.source.bundleIdentifier != selfBundleID
            && knownWeights.insert(sample.uuid.uuidString).inserted {
            context.insert(WeightEntry(
                date: sample.startDate,
                kg: sample.quantity.doubleValue(for: .gramUnit(with: .kilo)),
                note: "Apple Health",
                externalID: sample.uuid.uuidString
            ))
            importedSamples += 1
        }

        for sample in await samples(.bodyFatPercentage, start: start)
        where sample.sourceRevision.source.bundleIdentifier != selfBundleID
            && knownMeasures.insert(sample.uuid.uuidString).inserted {
            context.insert(MeasurementEntry(
                date: sample.startDate,
                type: "Body fat",
                value: sample.quantity.doubleValue(for: .percent()) * 100,
                note: "Apple Health",
                externalID: sample.uuid.uuidString
            ))
            importedSamples += 1
        }

        for sample in await samples(.height, start: start)
        where sample.sourceRevision.source.bundleIdentifier != selfBundleID
            && knownMeasures.insert(sample.uuid.uuidString).inserted {
            context.insert(MeasurementEntry(
                date: sample.startDate,
                type: "Height",
                value: sample.quantity.doubleValue(for: .meterUnit(with: .centi)),
                note: "Apple Health",
                externalID: sample.uuid.uuidString
            ))
            importedSamples += 1
        }

        for sample in await samples(.leanBodyMass, start: start)
        where sample.sourceRevision.source.bundleIdentifier != selfBundleID
            && knownMeasures.insert(sample.uuid.uuidString).inserted {
            context.insert(MeasurementEntry(
                date: sample.startDate,
                type: "Muscle mass",
                value: sample.quantity.doubleValue(for: .gramUnit(with: .kilo)),
                note: "Apple Health",
                externalID: sample.uuid.uuidString
            ))
            importedSamples += 1
        }

        // Import external water logs from Apple Health (last 30 days) without duplicating PulseFit's writes.
        let hydrationSince = calendar.date(byAdding: .day, value: -min(days, 30), to: calendar.startOfDay(for: .now)) ?? start
        for sample in await samples(.dietaryWater, start: hydrationSince)
        where sample.sourceRevision.source.bundleIdentifier != selfBundleID
            && cache.importedWaterUUIDs.insert(sample.uuid.uuidString).inserted {
            let ml = sample.quantity.doubleValue(for: .literUnit(with: .milli))
            if ml > 0 {
                context.insert(WaterEntry(date: sample.startDate, ml: ml))
                importedSamples += 1
            }
        }

        // Sleep analysis (overlapping samples from Watch + iPhone counted once).
        do {
            let sleep = try await HKSampleQueryDescriptor(
                predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate)]
            ).result(for: store)
            let asleep = HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)
            let intervals = sleep.filter { asleep.contains($0.value) }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            // A night belongs to the day you wake up; after 6 pm counts towards tomorrow.
            let grouped = Dictionary(grouping: intervals) { calendar.startOfDay(for: $0.end.addingTimeInterval(6 * 3600)) }
            for (date, list) in grouped {
                day(date).sleepHours = Self.unionHours(list)
                importedSamples += 1
            }
        } catch { failures += 1 }

        // Workouts from Apple Health (including distance & active calories via statistics).
        do {
            let found = try await HKSampleQueryDescriptor(
                predicates: [.workout(HKQuery.predicateForSamples(withStart: start, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate)]
            ).result(for: store)
            var known = Set(context.all(Workout.self).map(\.externalID))
            for item in found
            where item.sourceRevision.source.bundleIdentifier != selfBundleID
                && known.insert(item.uuid.uuidString).inserted {
                let kind = Self.workoutKind(for: item.workoutActivityType)
                let distMeters = item.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meter())
                    ?? item.statistics(for: HKQuantityType(.distanceCycling))?.sumQuantity()?.doubleValue(for: .meter())
                    ?? 0
                let kcal = item.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
                context.insert(Workout(
                    date: item.startDate,
                    name: "\(kind) (Apple Health)",
                    kind: kind,
                    minutes: max(item.duration / 60, 1),
                    distanceKm: distMeters / 1000,
                    calories: kcal,
                    notes: item.sourceRevision.source.name,
                    externalID: item.uuid.uuidString
                ))
                importedSamples += 1
            }
        } catch { failures += 1 }

        try? context.save()
        lastReadCount = importedSamples
        UserDefaults.standard.set(Date.now, forKey: "healthLastSync")
        if failures == 0 {
            status = "Synced"
            record(.read, "Synced \(importedSamples) data point(s) (\(days)d)")
        } else {
            status = "Synced · \(failures) unavailable"
            record(.read, "Synced \(importedSamples) point(s); \(failures) unavailable")
        }
    }

    // MARK: - Write Operations (Device -> Apple Health)

    @discardableResult
    func writeWeight(kg: Double, date: Date) async -> String? {
        guard isAvailable, writes, autoWriteWeight, kg > 0 else { return nil }
        let sample = HKQuantitySample(
            type: HKQuantityType(.bodyMass),
            quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
            start: date,
            end: date
        )
        do {
            try await store.save(sample)
            noteWrite("Saved weight (\(kg.clean) kg)")
            return sample.uuid.uuidString
        } catch {
            status = "Couldn't save weight"
            record(.info, "Weight write failed: \(error.localizedDescription)")
            return nil
        }
    }

    @discardableResult
    func writeMeasurement(type: String, value: Double, date: Date) async -> String? {
        guard isAvailable, writes, autoWriteMeasurements, value > 0 else { return nil }
        let sample: HKQuantitySample? = switch type {
        case "Body fat":
            HKQuantitySample(
                type: HKQuantityType(.bodyFatPercentage),
                quantity: HKQuantity(unit: .percent(), doubleValue: value / 100),
                start: date,
                end: date
            )
        case "Height":
            HKQuantitySample(
                type: HKQuantityType(.height),
                quantity: HKQuantity(unit: .meterUnit(with: .centi), doubleValue: value),
                start: date,
                end: date
            )
        case "Muscle mass":
            HKQuantitySample(
                type: HKQuantityType(.leanBodyMass),
                quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: value),
                start: date,
                end: date
            )
        default:
            nil
        }
        guard let sample else { return nil }
        do {
            try await store.save(sample)
            noteWrite("Saved \(type.lowercased()) (\(value.clean))")
            return sample.uuid.uuidString
        } catch {
            status = "Couldn't save \(type.lowercased())"
            record(.info, "\(type) write failed: \(error.localizedDescription)")
            return nil
        }
    }

    func writeWater(ml: Double, date: Date = .now) async {
        guard isAvailable, writes, autoWriteWater, ml > 0 else { return }
        let sample = HKQuantitySample(
            type: HKQuantityType(.dietaryWater),
            quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: ml),
            start: date,
            end: date
        )
        do {
            try await store.save(sample)
            noteWrite("Saved +\(ml.clean) ml water")
        } catch {
            status = "Couldn't save water"
            record(.info, "Water write failed: \(error.localizedDescription)")
        }
    }

    func writeNutrition(kcal: Double, protein: Double, carbs: Double, fat: Double, name: String, date: Date = .now) async {
        guard isAvailable, writes, autoWriteNutrition else { return }
        var toSave: [HKQuantitySample] = []
        if kcal > 0 {
            toSave.append(HKQuantitySample(type: HKQuantityType(.dietaryEnergyConsumed), quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal), start: date, end: date))
        }
        if protein > 0 {
            toSave.append(HKQuantitySample(type: HKQuantityType(.dietaryProtein), quantity: HKQuantity(unit: .gram(), doubleValue: protein), start: date, end: date))
        }
        if carbs > 0 {
            toSave.append(HKQuantitySample(type: HKQuantityType(.dietaryCarbohydrates), quantity: HKQuantity(unit: .gram(), doubleValue: carbs), start: date, end: date))
        }
        if fat > 0 {
            toSave.append(HKQuantitySample(type: HKQuantityType(.dietaryFatTotal), quantity: HKQuantity(unit: .gram(), doubleValue: fat), start: date, end: date))
        }
        guard !toSave.isEmpty else { return }
        do {
            try await store.save(toSave)
            noteWrite("Saved meal \(name) (\(kcal.clean) kcal)")
        } catch {
            status = "Couldn't save meal"
            record(.info, "Meal write failed: \(error.localizedDescription)")
        }
    }

    @discardableResult
    func writeWorkout(kind: String, start: Date, minutes: Double, distanceKm: Double = 0, calories: Double = 0) async -> String? {
        guard isAvailable, writes, autoWriteWorkouts, minutes > 0 else { return nil }
        do {
            let uuid = try await Self.saveWorkout(
                store: store,
                kind: kind,
                start: start,
                minutes: minutes,
                distanceKm: distanceKm,
                calories: calories
            )
            noteWrite("Saved \(kind) (\(minutes.clean) min)")
            return uuid
        } catch {
            status = "Couldn't save workout"
            record(.info, "Workout write failed: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Helpers

    private func noteWrite(_ summary: String) {
        cache.lastWriteDate = .now
        cache.lastWriteSummary = summary
        lastWriteBanner = summary
        record(.write, summary)
    }

    private func record(_ direction: HealthActivityEvent.Direction, _ message: String) {
        cache.events.insert(HealthActivityEvent(direction: direction, message: message), at: 0)
        if cache.events.count > 20 {
            cache.events = Array(cache.events.prefix(20))
        }
        cache.save()
    }

    private func samples(_ identifier: HKQuantityTypeIdentifier, start: Date) async -> [HKQuantitySample] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        return (try? await descriptor.result(for: store)) ?? []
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

    nonisolated static func workoutKind(for activityType: HKWorkoutActivityType) -> String {
        switch activityType {
        case .running: "Running"
        case .cycling: "Cycling"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .walking, .hiking, .swimming, .rowing, .elliptical, .highIntensityIntervalTraining, .yoga: "Cardio"
        default: "Cardio"
        }
    }

    nonisolated private static func saveWorkout(
        store: HKHealthStore,
        kind: String,
        start: Date,
        minutes: Double,
        distanceKm: Double,
        calories: Double
    ) async throws -> String? {
        let end = start.addingTimeInterval(minutes * 60)
        let config = HKWorkoutConfiguration()
        config.activityType = switch kind {
        case "Running": .running
        case "Cycling": .cycling
        case "Cardio": .mixedCardio
        case "Home": .functionalStrengthTraining
        default: .traditionalStrengthTraining
        }

        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        try await builder.beginCollection(at: start)

        var attached: [HKSample] = []
        if calories > 0 {
            attached.append(HKQuantitySample(
                type: HKQuantityType(.activeEnergyBurned),
                quantity: HKQuantity(unit: .kilocalorie(), doubleValue: calories),
                start: start,
                end: end
            ))
        }
        if distanceKm > 0 {
            let distanceType = kind == "Cycling" ? HKQuantityType(.distanceCycling) : HKQuantityType(.distanceWalkingRunning)
            attached.append(HKQuantitySample(
                type: distanceType,
                quantity: HKQuantity(unit: .meterUnit(with: .kilo), doubleValue: distanceKm),
                start: start,
                end: end
            ))
        }
        if !attached.isEmpty {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                builder.add(attached) { success, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: HealthWriteError.failed("Could not attach workout samples."))
                    }
                }
            }
        }

        try await builder.endCollection(at: end)
        let workout = try await builder.finishWorkout()
        return workout?.uuid.uuidString
    }
}
