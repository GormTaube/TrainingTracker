import SwiftUI
import SwiftData

@main
struct TrainingTrackerApp: App {
    @State private var restTimer = RestTimer()
    @State private var showSplash = true
    @AppStorage("appearance") private var appearance: Appearance = .system
    /// The menu is open: the status bar turns light on the charcoal menu.
    @State private var menuOpen = false

    /// What the app draws in: the Appearance setting, or the phone's own setting.
    private var drawnScheme: ColorScheme {
        appearance.effective.colorScheme
            ?? (UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .dark : .light)
    }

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
            .onPreferenceChange(MenuOpenKey.self) { menuOpen = $0 }
            // The status bar follows the window's colour scheme, so the window goes dark while
            // the menu is open; the app itself keeps drawing in the scheme it was in.
            .modifier(PinColorScheme(scheme: menuOpen ? drawnScheme : nil))
            .preferredColorScheme(menuOpen ? .dark : appearance.effective.colorScheme)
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
            WorkoutExercise.self,
            BodyMeasurement.self,
            Plan.self,
            PlanWorkout.self,
            PlanItem.self,
            Photo.self,
            MachineSetting.self,
            ExerciseNote.self,
        ])
    }
}

/// Set by RootView while the menu is open (or opening).
struct MenuOpenKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Keeps the views in a given colour scheme while the window is forced into another one.
private struct PinColorScheme: ViewModifier {
    let scheme: ColorScheme?

    // One branch only: an if/else here swapped the whole app's view tree when the menu opened,
    // which reset RootView (the menu closed again at once and the page started over).
    func body(content: Content) -> some View {
        content.transformEnvironment(\.colorScheme) { value in
            if let scheme { value = scheme }
        }
    }
}
