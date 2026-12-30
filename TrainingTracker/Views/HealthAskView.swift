import SwiftUI
import SwiftData

/// Asked once, after the first workout's summary (Gorm, 30 Dec): what Apple Health is for, before
/// the iPhone's own permission page. "Connect" also saves the workout that was just finished.
struct HealthAskView: View {
    /// The workout that was just finished.
    let workout: Workout?

    static let askedKey = "health.asked"

    /// Never asked, neither here nor from Settings.
    static var isDue: Bool {
        !DemoData.isOn && !UserDefaults.standard.bool(forKey: askedKey) && HealthService.shared.status == .notDetermined
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("healthConnected") private var healthConnected = false
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "") { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Connect\nApple Health").paragraph(.mono(32)).padding(.top, 23)
                    Text("Your workout is done. WERKS can save it to Health, and read what your phone already knows.")
                        .paragraph(.rounded(16))
                        .padding(.top, 32)
                    row("Workouts", "Finished workouts are saved to Apple Health").padding(.top, 40)
                    row("Height and weight", "Your weight history goes into Tracking").padding(.top, 32)
                    row("Sex and date of birth", "To compare your lifts with people like you").padding(.top, 32)
                    Text("You choose what to share on the next page. You can change it later in Settings.")
                        .paragraph(.rounded(12))
                        .padding(.top, 40)
                }
                .padding(.bottom, 32)
            }
            .scrollFade()
            VStack(spacing: 8) {
                Button("Connect") { connect() }
                    .buttonStyle(PillButtonStyle())
                    .disabled(asking)
                Button("Not now") { dismiss() }
                    .buttonStyle(PillButtonStyle.secondary)
            }
            .padding(.bottom, Theme.bottomInset)
        }
        .padding(.horizontal, Theme.margin)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .bottom)
        .onAppear { UserDefaults.standard.set(true, forKey: Self.askedKey) }
    }

    private func row(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).type(.mono(16))
            Text(text).paragraph(.rounded(12))
        }
    }

    private func connect() {
        asking = true
        Task {
            healthConnected = await HealthService.shared.requestAccess()
            HealthService.shared.fillProfile()
            await BodySync.shared.sync(in: context)
            if healthConnected, let workout, !workout.savedToHealth {
                workout.savedToHealth = await HealthService.shared.saveStrengthWorkout(
                    start: workout.startedAt ?? workout.date, end: workout.finishedAt ?? .now)
                try? context.save()
            }
            dismiss()
        }
    }
}
