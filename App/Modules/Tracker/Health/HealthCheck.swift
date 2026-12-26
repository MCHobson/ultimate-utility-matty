import HealthKit
import SwiftUI

/// Test of Apple Health access on this install (2026-12-26): asks to read
/// weight and workouts and shows what comes back. With a free Apple ID the
/// Health permission may not survive Sideloadly's re-signing; this finds out.
/// Read only; nothing is stored or sent anywhere.
enum HealthCheck {
    struct Weight: Sendable {
        var value: Double
        var unit: String
        var date: Date
    }

    struct Result: Sendable {
        var available = true
        var requestError: String?
        var latestWeight: Weight?
        var weightError: String?
        var workoutsLast30Days: Int?
        var workoutError: String?
    }

    nonisolated static func run() async -> Result {
        guard HKHealthStore.isHealthDataAvailable() else { return Result(available: false) }
        let store = HKHealthStore()
        var result = Result()
        do {
            try await store.requestAuthorization(toShare: [], read: [HKQuantityType(.bodyMass), HKWorkoutType.workoutType()])
        } catch {
            result.requestError = error.localizedDescription
            return result
        }

        switch await latestWeight(store: store) {
        case .success(let weight): result.latestWeight = weight
        case .failure(let message): result.weightError = message.text
        }
        let since = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        switch await workoutCount(store: store, since: since) {
        case .success(let count): result.workoutsLast30Days = count
        case .failure(let message): result.workoutError = message.text
        }
        return result
    }

    struct Message: Error, Sendable { var text: String }

    private nonisolated static func latestWeight(store: HKHealthStore) async -> Swift.Result<Weight?, Message> {
        let usesPounds = Locale.current.measurementSystem == .us
        return await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: HKQuantityType(.bodyMass), predicate: nil, limit: 1,
                                      sortDescriptors: [sort]) { _, samples, error in
                if let error {
                    continuation.resume(returning: .failure(Message(text: error.localizedDescription)))
                    return
                }
                guard let sample = samples?.first as? HKQuantitySample else {
                    continuation.resume(returning: .success(nil))
                    return
                }
                let unit = usesPounds ? HKUnit.pound() : HKUnit.gramUnit(with: .kilo)
                continuation.resume(returning: .success(Weight(value: sample.quantity.doubleValue(for: unit),
                                                               unit: usesPounds ? "lbs" : "kg",
                                                               date: sample.endDate)))
            }
            store.execute(query)
        }
    }

    private nonisolated static func workoutCount(store: HKHealthStore, since: Date) async -> Swift.Result<Int, Message> {
        await withCheckedContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: since, end: nil)
            let query = HKSampleQuery(sampleType: HKWorkoutType.workoutType(), predicate: predicate,
                                      limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error {
                    continuation.resume(returning: .failure(Message(text: error.localizedDescription)))
                } else {
                    continuation.resume(returning: .success(samples?.count ?? 0))
                }
            }
            store.execute(query)
        }
    }
}

/// The "Apple Health" section on the Today placeholder screen.
struct HealthCheckSection: View {
    @State private var result: HealthCheck.Result?
    @State private var running = false

    var body: some View {
        Section {
            Button(running ? "Checking…" : "Connect and check") {
                running = true
                Task {
                    let outcome = await HealthCheck.run()
                    result = outcome
                    running = false
                }
            }
            .disabled(running)
            .accessibilityIdentifier("health.check")

            if let result {
                if !result.available {
                    Text("Apple Health isn't available on this device.")
                } else if let error = result.requestError {
                    LabeledContent("Permission", value: "Failed")
                    Text(error).font(.caption).foregroundStyle(.red)
                } else {
                    LabeledContent("Permission", value: "Asked")
                    if let weight = result.latestWeight {
                        LabeledContent("Latest weight",
                                       value: "\(weight.value.formatted(.number.precision(.fractionLength(0...1)))) \(weight.unit)")
                        LabeledContent("Weighed", value: weight.date.formatted(date: .abbreviated, time: .shortened))
                    } else if let error = result.weightError {
                        LabeledContent("Latest weight", value: "Error")
                        Text(error).font(.caption).foregroundStyle(.red)
                    } else {
                        LabeledContent("Latest weight", value: "None found")
                    }
                    if let count = result.workoutsLast30Days {
                        LabeledContent("Workouts, last 30 days", value: "\(count)")
                    } else if let error = result.workoutError {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
            }
        } header: {
            Text("Apple Health (test)")
        } footer: {
            Text("Reads only your weight and workouts, on this iPhone. \"None found\" means either there's no data or access was turned off: check Settings → Health → Data Access & Devices → Utility.")
        }
    }
}
