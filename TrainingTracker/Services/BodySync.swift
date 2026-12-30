import Foundation
import HealthKit
import SwiftData

/// Weight, height and lean body mass both ways between Tracking and Apple Health (Gorm, 29 Dec).
/// Read: at launch, when the app comes back to the front, and while it's open. Entries that came
/// from Health carry `fromHealth` (the "Apple Health" tag). Written: entries logged in WERKS from
/// now on. Notes and pictures never leave WERKS.
@MainActor
final class BodySync {
    static let shared = BodySync()

    private struct Kind {
        let name: String
        let type: HKQuantityType
        let unit: HKUnit
        let unitText: String
    }

    private static let kinds = [
        Kind(name: "Weight", type: HKQuantityType(.bodyMass), unit: .gramUnit(with: .kilo), unitText: "kg"),
        Kind(name: "Height", type: HKQuantityType(.height), unit: .meterUnit(with: .centi), unitText: "cm"),
        Kind(name: "Lean body mass", type: HKQuantityType(.leanBodyMass), unit: .gramUnit(with: .kilo), unitText: "kg"),
    ]

    /// What the permission sheet asks for on top of workouts.
    nonisolated static let sampleTypes: Set<HKSampleType> = [
        HKQuantityType(.bodyMass), HKQuantityType(.height), HKQuantityType(.leanBodyMass),
    ]

    private static let hiddenKey = "health.hiddenEntries"
    private let store = HKHealthStore()
    private var context: ModelContext?
    private var observers: [HKObserverQuery] = []
    private var syncing = false
    private var again = false

    /// Health samples not to bring back: deleted in WERKS, or replaced by an edit.
    private var hidden: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.hiddenKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Self.hiddenKey) }
    }

    // MARK: Read

    /// Safe to call often: before Health has been asked it does nothing (it never shows the sheet).
    func sync(in context: ModelContext) async {
        // Dummy data and Health stay apart.
        guard !DemoData.isOn else { return }
        self.context = context
        guard HKHealthStore.isHealthDataAvailable() else { return }
        if syncing { again = true; return }
        syncing = true
        defer { syncing = false }
        repeat {
            again = false
            for kind in Self.kinds { await read(kind, in: context) }
        } while again
        observe()
    }

    private func read(_ kind: Kind, in context: ModelContext) async {
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: kind.type)],
                                            sortDescriptors: [SortDescriptor(\.endDate)])
        // Not asked yet, or the phone is locked: try again next time.
        guard let samples = try? await query.result(for: store), !samples.isEmpty else { return }

        // Read after the wait, so an entry saved meanwhile is known.
        let all = (try? context.fetch(FetchDescriptor<BodyMeasurement>())) ?? []
        let entries = all.filter { $0.kind.caseInsensitiveCompare(kind.name) == .orderedSame }
        var known = Set(entries.compactMap(\.healthID)).union(hidden)
        let calendar = Calendar.current
        var unlinked = Dictionary(grouping: entries.filter { $0.healthID == nil }) { calendar.startOfDay(for: $0.date) }
        var changed = false

        for sample in samples {
            let id = sample.uuid.uuidString
            guard known.insert(id).inserted else { continue }
            let value = (sample.quantity.doubleValue(for: kind.unit) * 100).rounded() / 100
            let day = calendar.startOfDay(for: sample.endDate)
            // The same weighing already here (a FitNotes import that also went to Health): link it.
            if let index = unlinked[day]?.firstIndex(where: { abs($0.value - value) < 0.051 }),
               let match = unlinked[day]?.remove(at: index) {
                match.healthID = id
            } else {
                let entry = BodyMeasurement(date: sample.endDate, kind: kind.name, value: value, unit: kind.unitText)
                entry.healthID = id
                // Our own samples come back after a reinstall; those aren't "from Apple Health".
                entry.fromHealth = sample.sourceRevision.source != HKSource.default()
                context.insert(entry)
            }
            changed = true
        }
        if changed { try? context.save() }
    }

    /// While the app is open, Health tells when something new is saved.
    private func observe() {
        guard observers.isEmpty else { return }
        for kind in Self.kinds {
            let query = HKObserverQuery(sampleType: kind.type, predicate: nil) { _, done, error in
                done()
                Task { @MainActor in
                    if error != nil {
                        // Health hasn't been asked yet: set up again at the next sync.
                        BodySync.shared.observers = []
                    } else if let context = BodySync.shared.context {
                        await BodySync.shared.sync(in: context)
                    }
                }
            }
            observers.append(query)
            store.execute(query)
        }
    }

    // MARK: Write

    /// Saves a new or changed WERKS entry. Health samples can't be edited, so a change replaces
    /// the old one. Entries that came from Health keep their change in WERKS only.
    func push(_ entry: BodyMeasurement, in context: ModelContext) {
        guard !DemoData.isOn, !entry.fromHealth,
              let kind = Self.kinds.first(where: { $0.name.caseInsensitiveCompare(entry.kind) == .orderedSame }),
              kind.unitText == entry.unit, entry.value > 0,
              HKHealthStore.isHealthDataAvailable(),
              store.authorizationStatus(for: kind.type) == .sharingAuthorized else { return }
        let old = entry.healthID
        let sample = HKQuantitySample(type: kind.type, quantity: HKQuantity(unit: kind.unit, doubleValue: entry.value),
                                      start: entry.date, end: entry.date)
        // Known before it is saved, so the read above never takes it for a new one.
        entry.healthID = sample.uuid.uuidString
        if let old { hidden.insert(old) }
        try? context.save()
        Task {
            do {
                try await store.save(sample)
            } catch {
                // Not saved: the entry stays in WERKS, and the old sample stays in Health.
                return
            }
            if let old { await removeSample(old, kind) }
        }
    }

    /// Before an entry is deleted: its own sample goes from Health too. One from another app can't
    /// be deleted by us, so it is only kept from coming back.
    func forget(_ entry: BodyMeasurement) {
        guard !DemoData.isOn, let id = entry.healthID else { return }
        hidden.insert(id)
        guard !entry.fromHealth,
              let kind = Self.kinds.first(where: { $0.name.caseInsensitiveCompare(entry.kind) == .orderedSame }) else { return }
        Task { await removeSample(id, kind) }
    }

    private func removeSample(_ id: String, _ kind: Kind) async {
        guard let uuid = UUID(uuidString: id) else { return }
        _ = try? await store.deleteObjects(of: kind.type, predicate: HKQuery.predicateForObjects(with: [uuid]))
    }
}
