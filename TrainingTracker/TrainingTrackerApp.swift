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

struct RootView: View {
    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Today", systemImage: "dumbbell") }
            ExercisesView()
                .tabItem { Label("Exercises", systemImage: "list.bullet") }
            HistoryView()
                .tabItem { Label("History", systemImage: "calendar") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
