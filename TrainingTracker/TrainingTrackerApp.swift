import SwiftUI
import SwiftData

@main
struct TrainingTrackerApp: App {
    @State private var restTimer = RestTimer()
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .environment(restTimer)
            .task {
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(.easeOut(duration: 0.4)) { showSplash = false }
            }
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
