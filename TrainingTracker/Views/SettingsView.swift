import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Figma "09 Settings 1": Rounded 12 section labels, Mono 16 rows with the value or an icon
/// on the right, Rounded 12 notes under a row.
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("defaultRestSeconds") private var defaultRest = 120
    @AppStorage("healthConnected") private var healthConnected = false
    @AppStorage("appearance") private var appearance: Appearance = .system
    /// Connected, but the weight sync was never asked for.
    @State private var healthMore = false
    @State private var editingRest = false
    @State private var addedNote = "Adds the ones you're missing. Yours stay as they are."
    @AppStorage(DemoData.key) private var demo = false
    @Environment(RestTimer.self) private var restTimer
    @State private var demoNote = DemoData.isOn
        ? "Switch off to get your own data back. What you log now goes away with the dummy data."
        : "Fills the app with 12 weeks of made-up training. Your own data is kept apart."
    @State private var restSignal: RestSignal = .notAsked
    @State private var export: TrainingCSV?
    @State private var showExport = false
    @State private var exportError: String?

    private var version: String {
        let info = Bundle.main.infoDictionary
        return (info?["CFBundleShortVersionString"] as? String).map { "\($0) Alpha" } ?? "0.1 Alpha"
    }

    private var healthNote: String {
        if healthConnected {
            return healthMore ? "Finished workouts are saved to Health. Tap to fill in your weight and profile too."
                : "Finished workouts are saved to Health, and body measurements stay in sync."
        }
        if HealthService.shared.status == .sharingDenied {
            return "Workouts aren't saved to Health. Allow it in the Health app: Sharing > Apps > WERKS."
        }
        return "Save finished workouts to Health."
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScreenHeader(title: "Settings")
                    .padding(.horizontal, Theme.margin)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SettingsSection("Workouts", top: 23) {
                            VStack(alignment: .leading, spacing: 28) {
                                SettingsRow("Default rest timer", value: defaultRest.minutesSeconds) {
                                    editingRest = true
                                }
                                SettingsRow("Rest signal", value: restSignal.label,
                                            note: "A notification when your rest is over, also with the phone locked.") {
                                    if restSignal == .notAsked {
                                        Task { restSignal = await RestSignal.ask() }
                                    } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                                        openURL(url)
                                    }
                                }
                            }
                            .padding(.bottom, 28)
                            .task(id: scenePhase) { restSignal = await RestSignal.status() }
                        }
                        SettingsRow("Add common exercises", icon: .plus, note: addedNote) {
                            let count = ExerciseLibrary.addMissing(in: context)
                            addedNote = count == 0 ? "You already have them all."
                                : "\(count) \(count == 1 ? "exercise" : "exercises") added."
                        }
                        GymSection()
                        SettingsSection("Connections", top: 32) {
                            SettingsRow("Apple Health",
                                        value: healthConnected ? "Connected"
                                            : HealthService.shared.status == .sharingDenied ? "Not allowed" : "Connect",
                                        note: healthNote) {
                                if HealthService.shared.status == .sharingDenied {
                                    // iOS asks only once; after "Don't Allow" it's switched on in Health.
                                    if let url = URL(string: "x-apple-health://") { openURL(url) }
                                } else {
                                    Task {
                                        healthConnected = await HealthService.shared.requestAccess()
                                        healthMore = await HealthService.shared.hasMoreToAsk()
                                        HealthService.shared.fillProfile()
                                        await BodySync.shared.sync(in: context)
                                    }
                                }
                            }
                            // The stored flag could say Connected after "Don't Allow" or a later switch-off.
                            .onAppear { healthConnected = HealthService.shared.isConnected }
                            .task { healthMore = await HealthService.shared.hasMoreToAsk() }
                            .onChange(of: scenePhase) { _, phase in
                                if phase == .active { healthConnected = HealthService.shared.isConnected }
                            }
                        }
                        SettingsSection("Data", top: 32) {
                            VStack(alignment: .leading, spacing: 28) {
                                NavigationLink {
                                    ImportView()
                                } label: {
                                    SettingsRowLabel("Import training data", icon: .download, note: "CSV-format")
                                }
                                .buttonStyle(.plain)
                                SettingsRow("Export training data", icon: .upload, note: "CSV, readable by FitNotes 2 and spreadsheets") {
                                    makeExport()
                                }
                                VStack(alignment: .leading, spacing: 8) {
                                    Toggle(isOn: Binding(get: { demo }, set: { switchDemo($0) })) {
                                        Text("Dummy data").type(.rounded(16))
                                    }
                                    .toggleStyle(WerksToggleStyle())
                                    Text(demoNote).paragraph(.rounded(12))
                                }
                            }
                        }
                        SettingsSection("App", top: 32) {
                            VStack(alignment: .leading, spacing: 28) {
                                // Day / Night from the Figma variable modes; tap to step through.
                                if Appearance.nightReady {
                                SettingsRow("Appearance", value: appearance.rawValue,
                                            note: "Day, Night, or follow the phone") {
                                    let all = Appearance.allCases
                                    appearance = all[(all.firstIndex(of: appearance)! + 1) % all.count]
                                }
                                }
                                SettingsRowLabel("Version", value: version)
                            }
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 32)
                }
                .scrollFade()
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .figmaOverlay("settings")
            .fileExporter(isPresented: $showExport, document: export, contentType: .commaSeparatedText,
                          defaultFilename: "Werks-\(Date.now.formatted(.iso8601.year().month().day())).csv") { _ in }
            // 28 Dec run-through: WERKS cards instead of system alerts.
            .overlay {
                if editingRest {
                    RestTimerCard(seconds: defaultRest) { defaultRest = $0 } onClosed: { editingRest = false }
                }
                if let error = exportError {
                    ConfirmCard(title: "Export failed",
                                message: "The file couldn't be made (\(error)). Your training data is fine.",
                                action: "Try again") {
                        exportError = nil
                        makeExport()
                    } onCancel: { exportError = nil }
                }
            }
        }
    }

    /// Settings > Dummy data (Gorm, 30 Dec): the app starts over on Home with the other database.
    private func switchDemo(_ on: Bool) {
        if on {
            var running = FetchDescriptor<Workout>(predicate: #Predicate { $0.isActive })
            running.fetchLimit = 1
            guard ((try? context.fetchCount(running)) ?? 0) == 0 else {
                demoNote = "Finish your workout first."
                return
            }
            if !DemoData.turnOn() { demoNote = "The dummy data couldn't be made. Your own data is fine." }
        } else {
            restTimer.stop()
            DemoData.turnOff()
        }
    }

    private func makeExport() {
        do {
            let sets = try context.fetch(FetchDescriptor<SetEntry>())
            export = TrainingCSV(text: TrainingCSV.fitNotes(sets.filter { $0.isDone && $0.workout?.isActive == false }))
            showExport = true
        } catch {
            exportError = error.localizedDescription
        }
    }
}

/// Rounded 12 label, then the rows 16 pt below it (`top` = space above the label).
struct SettingsSection<Content: View>: View {
    let title: String
    let top: CGFloat
    @ViewBuilder var content: Content

    init(_ title: String, top: CGFloat, @ViewBuilder content: () -> Content) {
        self.title = title
        self.top = top
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).type(.rounded(12))
            content
        }
        .padding(.top, top)
    }
}

/// Mono 16 title, a Mono 16 value or a 24 pt icon on the right, optional Rounded 12 note 8 pt below.
struct SettingsRowLabel: View {
    let title: String
    var value: String?
    var icon: AppIcon?
    var note: String?
    /// Names (gyms) are Mono like exercise names (Gorm 28 Dec).
    var monoTitle = false

    init(_ title: String, value: String? = nil, icon: AppIcon? = nil, note: String? = nil, monoTitle: Bool = false) {
        self.monoTitle = monoTitle
        self.title = title
        self.value = value
        self.icon = icon
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                // 28 Dec export: row titles Rounded 16, values Mono 16.
                Text(title).type(monoTitle ? .mono(16) : .rounded(16))
                Spacer(minLength: 8)
                if let value { Text(value).type(.mono(16)) }
                if let icon { IconView(icon, size: 24).frame(height: 16) }
            }
            if let note { Text(note).paragraph(.rounded(12)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct SettingsRow: View {
    let label: SettingsRowLabel
    let action: () -> Void

    init(_ title: String, value: String? = nil, icon: AppIcon? = nil, note: String? = nil, action: @escaping () -> Void) {
        label = SettingsRowLabel(title, value: value, icon: icon, note: note)
        self.action = action
    }

    var body: some View {
        Button(action: action) { label }
            .buttonStyle(.plain)
    }
}

/// All done sets as a FitNotes 2 style CSV, so the file can go back into FitNotes or a sheet.
struct TrainingCSV: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        text = configuration.file.regularFileContents.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }

    static func fitNotes(_ sets: [SetEntry]) -> String {
        let day = DateFormatter()
        day.calendar = Calendar(identifier: .gregorian)
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        var lines = ["Date,Exercise,Category,Weight (kg),Weight (lbs),Reps,Distance,Distance Unit,Time,Notes,Kind"]
        let sorted = sets.sorted {
            ($0.workout?.date ?? .distantPast, $0.order) < ($1.workout?.date ?? .distantPast, $1.order)
        }
        for set in sorted {
            guard let exercise = set.exercise, let date = set.workout?.date else { continue }
            let name = set.variant.map { "\(exercise.name) · \($0.name)" } ?? exercise.name
            let kind: String = switch exercise.kind {
            case .weightReps, .bodyweightReps: "wr"
            case .reps: "r"
            case .weightTime: "wt"
            case .time: "t"
            case .distanceTime: "dt"
            }
            let time = set.seconds > 0
                ? String(format: "%d:%02d:%02d", set.seconds / 3600, set.seconds / 60 % 60, set.seconds % 60) : ""
            let fields = [
                day.string(from: date), name, exercise.category?.name ?? "",
                String(format: "%.2f", set.weightKg), String(format: "%.2f", set.weightKg * 2.20462),
                "\(set.reps)", set.distanceMeters > 0 ? String(format: "%.2f", set.distanceMeters / 1000) : "",
                set.distanceMeters > 0 ? "km" : "", time, set.notes, kind,
            ]
            lines.append(fields.map(csvField).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func csvField(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

/// Figma toggle: 64 × 32 track, 32 pt knob. On: accent knob on the right, accent track at 50 %.
/// Off: charcoal knob on the left, grey track.
struct WerksToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 16) {
                configuration.label
                Spacer(minLength: 0)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? Theme.accent.opacity(0.55) : Theme.ink.opacity(0.4))
                        .frame(width: 64, height: 32)
                    Circle()
                        .fill(configuration.isOn ? Theme.accent : Theme.ink)
                        .frame(width: 32, height: 32)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

/// Bottom sage card for the default rest: the Your maxes row (Mono 32 time, 32 pt − / +, 15 s), Save above an outlined Cancel, 32 pt from the card's bottom.
struct RestTimerCard: View {
    @State var seconds: Int
    var onSave: (Int) -> Void
    var onClosed: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(alignment: .leading, spacing: 0) {
                Text("DEFAULT REST TIMER").type(.mono(16)).buildIn(0, shown: shown)
                Text("New exercises start with this rest. Each exercise can have its own.")
                    .paragraph(.rounded(16))
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 24)
                    .buildIn(1, shown: shown)
                // Gorm (28 Dec): the same row as Your maxes.
                FormStepper(title: "Rest", value: seconds.minutesSeconds, large: true,
                            onMinus: { seconds = max(0, seconds - 15) },
                            onPlus: { seconds = min(3600, seconds + 15) })
                .padding(.top, 32)
                .buildIn(2, shown: shown)
                Button("Save") { onSave(seconds); close() }
                    .buttonStyle(CardPillStyle())
                    .padding(.top, 32)
                    .buildIn(3, shown: shown)
                Button("Cancel") { close() }
                    .buttonStyle(CardPillStyle(foreground: Theme.ink, outlined: true))
                    .padding(.top, 8)
                    .buildIn(3, shown: shown)
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
            .cardOutline(cornerRadius: 40)
            .cardShadow(shown)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, Theme.bottomInset)
            .offset(y: shown ? 0 : 72)
            .scaleEffect(shown ? 1 : 0.96, anchor: .bottom)
            .opacity(shown ? 1 : 0)
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private func close() {
        withAnimation(CardMotion.close) { shown = false } completion: { onClosed() }
    }
}
