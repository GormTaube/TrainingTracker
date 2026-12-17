import SwiftUI
import SwiftData

struct SettingsView: View {
    @AppStorage("defaultRestSeconds") private var defaultRest = 120
    @State private var healthStatus: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Workouts") {
                    Stepper("Default rest: \(defaultRest) s", value: $defaultRest, in: 0...600, step: 15)
                }
                Section {
                    Button("Connect Apple Health") {
                        Task {
                            let ok = await HealthService.shared.requestAccess()
                            healthStatus = ok ? "Connected. Finished workouts are saved to Health." : "Apple Health isn't available on this device."
                        }
                    }
                    if let healthStatus {
                        Text(healthStatus).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Apple Health")
                }
                Section("Data") {
                    NavigationLink("Import from FitNotes 2") { ImportView() }
                }
                Section {
                    LabeledContent("Version", value: "0.1 wireframe")
                }
            }
            .navigationTitle("Settings")
            .menuToolbar()
        }
    }
}
