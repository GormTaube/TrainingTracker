import Foundation
import HealthKit

/// Saves finished workouts to Apple Health.
final class HealthService {
    static let shared = HealthService()
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Health only tells an app whether it may WRITE a type, so "connected" = may save workouts.
    var status: HKAuthorizationStatus {
        isAvailable ? store.authorizationStatus(for: HKObjectType.workoutType()) : .sharingDenied
    }

    var isConnected: Bool { status == .sharingAuthorized }

    /// Shows the Health permission sheet the first time (iOS never shows it again after that).
    /// Returns whether workouts may now be saved; finishing the sheet without allowing is false.
    func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: [HKObjectType.workoutType()],
                                                 read: [HKQuantityType(.bodyMass)])
        } catch {
            return false
        }
        return isConnected
    }

    /// Saves a strength training workout from START to FINISH.
    func saveStrengthWorkout(start: Date, end: Date) async -> Bool {
        guard isConnected else { return false }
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
