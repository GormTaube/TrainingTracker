import SwiftUI
import SwiftData

@main
struct TrainingTrackerApp: App {
    @State private var restTimer = RestTimer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(restTimer)
        }
        .modelContainer(for: [
            ExerciseCategory.self,
            Exercise.self,
            Variant.self,
            Workout.self,
            SetEntry.self,
            BodyMeasurement.self,
        ])
    }
}
