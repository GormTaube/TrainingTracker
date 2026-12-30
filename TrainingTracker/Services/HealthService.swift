import Foundation
import HealthKit

/// Saves finished workouts to Apple Health. Body measurements: see BodySync.
final class HealthService {
    static let shared = HealthService()
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Health only tells an app whether it may WRITE a type, so "connected" = may save workouts.
    var status: HKAuthorizationStatus {
        isAvailable ? store.authorizationStatus(for: HKObjectType.workoutType()) : .sharingDenied
    }

    var isConnected: Bool { status == .sharingAuthorized }

    private static let share = BodySync.sampleTypes.union([HKObjectType.workoutType()])
    private static let read = Set<HKObjectType>(BodySync.sampleTypes)
        .union([HKCharacteristicType(.biologicalSex), HKCharacteristicType(.dateOfBirth)])

    /// Something on the list was never asked for (connected before the weight sync existed).
    func hasMoreToAsk() async -> Bool {
        guard isAvailable else { return false }
        return (try? await store.statusForAuthorizationRequest(toShare: Self.share, read: Self.read)) == .shouldRequest
    }

    /// Shows the Health permission sheet the first time (iOS shows it again only for new items).
    /// Returns whether workouts may now be saved; finishing the sheet without allowing is false.
    func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: Self.share, read: Self.read)
        } catch {
            return false
        }
        return isConnected
    }

    /// Sex and year of birth for the strength comparison, where nothing is filled in yet.
    func fillProfile() {
        guard isAvailable else { return }
        let d = UserDefaults.standard
        if LifterProfile.sex == nil, let sex = try? store.biologicalSex().biologicalSex {
            if sex == .male { d.set(StrengthStandards.Sex.male.rawValue, forKey: LifterProfile.sexKey) }
            if sex == .female { d.set(StrengthStandards.Sex.female.rawValue, forKey: LifterProfile.sexKey) }
        }
        if d.integer(forKey: LifterProfile.birthYearKey) == 0,
           let year = try? store.dateOfBirthComponents().year {
            d.set(year, forKey: LifterProfile.birthYearKey)
        }
    }

    /// Saves a strength training workout from START to FINISH.
    func saveStrengthWorkout(start: Date, end: Date) async -> Bool {
        guard isConnected, !DemoData.isOn else { return false }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: start)
            try await builder.endCollection(at: end)
            return try await builder.finishWorkout() != nil
        } catch {
            return false
        }
    }
}
