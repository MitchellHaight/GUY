import Foundation
import GuyCore
import HealthKit

/// Sleep and resting heart rate from the Health app, only after the owner turns it on. Read only, and it goes nowhere but the owner's own Mac.
@MainActor enum SleepLink {
    private static let store = HKHealthStore(), sleep = HKCategoryType(.sleepAnalysis), pulse = HKQuantityType(.restingHeartRate)
    static var on: Bool { get { UserDefaults.standard.bool(forKey: "health") } set { UserDefaults.standard.set(newValue, forKey: "health") } }
    static func turnOn(_ guy: Guy) async -> String? {
        guard HKHealthStore.isHealthDataAvailable() else { return "This device has no Health data." }
        do { try await store.requestAuthorization(toShare: [], read: [sleep, pulse]) } catch { return "Health said no. \(error.localizedDescription)" }
        on = true; await read(guy); return ((try? guy.store.nights(14, today: guy.today)) ?? []).isEmpty ? "Nothing to read yet. Either there's no sleep in Health, or GUY isn't allowed to see it. Check in the Health app, under Sharing, Apps." : nil
    }
    static func read(_ guy: Guy) async {
        guard on else { return }
        let had = Dictionary(((try? guy.store.nights(15, today: guy.today)) ?? []).map { ($0.day.description, $0) }) { a, _ in a }
        for i in 0..<14 {
            let d = guy.today.adding(-i), (a, b) = Sleep.window(d)
            let s = (try? await HKSampleQueryDescriptor(predicates: [.categorySample(type: sleep, predicate: HKQuery.predicateForSamples(withStart: a, end: b))], sortDescriptors: []).result(for: store)) ?? []
            let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)), m = Sleep.minutes(s.filter { asleep.contains($0.value) }.map { ($0.startDate, $0.endDate) })
            let p = (try? await HKSampleQueryDescriptor(predicates: [.quantitySample(type: pulse, predicate: HKQuery.predicateForSamples(withStart: d.adding(-1).at(12), end: d.adding(1).at(0)))], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1).result(for: store))?.first?.quantity.doubleValue(for: .count().unitDivided(by: .minute()))
            // Only what's new, so nothing is sent to the Mac twice.
            if m != nil && m != had[d.description]?.minutes || p != nil && p != had[d.description]?.pulse { try? guy.store.night(d, minutes: m, pulse: p) }
        }
    }
}
