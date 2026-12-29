import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(RestTimer.self) private var restTimer
    @Query(filter: #Predicate<Workout> { $0.isActive }, sort: \Workout.date, order: .reverse)
    private var active: [Workout]
    @State private var summary: Workout?
    @Environment(\.openMenu) private var openMenu

    var body: some View {
        NavigationStack {
            if let workout = active.first {
                ActiveWorkoutView(workout: workout) { finish(workout) }
            } else {
                StartView(onStart: start)
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        .fullScreenCover(item: $summary) { workout in
            // In a stack so an exercise row can open its info page.
            NavigationStack {
                WorkoutSummaryView(workout: workout)
                    .toolbar(.hidden, for: .navigationBar)
            }
            // The summary is a full-screen cover, above the app's menu layer: a menu button in
            // here (an exercise page opened from the summary) would open the menu hidden
            // behind it. Close the summary first, then open the menu.
            .environment(\.openMenu) {
                summary = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { openMenu() }
            }
        }
    }

    /// Starts a workout; from a plan it comes filled with the planned exercises and sets.
    private func start(_ planned: PlanWorkout?) {
        let now = Date()
        let workout = Workout(date: now, startedAt: now, isActive: true)
        context.insert(workout)
        // Checked in at a gym (optional): its kit applies, and the plan swaps what it lacks.
        if let gym = GymStore.current {
            workout.gymID = gym.id.uuidString
            workout.gymName = gym.name
        }
        if let planned { workout.fill(from: planned, in: context) }
        try? context.save()
    }

    private func finish(_ workout: Workout) {
        let end = Date()
        workout.finishedAt = end
        workout.isActive = false
        // Sets that were planned but never logged don't belong to the finished workout, so an
        // exercise with nothing logged drops out of the summary and History.
        for set in workout.sets where !set.isDone {
            context.delete(set)
        }
        // The added-exercise list only matters while training; groups now come from logged sets.
        for entry in workout.entries {
            context.delete(entry)
        }
        restTimer.stop()
        // Nothing logged: no summary, and the empty workout isn't kept (or sent to Health).
        if !workout.sets.contains(where: \.isDone) {
            context.delete(workout)
            try? context.save()
            return
        }
        // A planned workout that was trained passes the turn to the plan's next workout.
        if let name = workout.planWorkoutName {
            let plans = (try? context.fetch(FetchDescriptor<Plan>(predicate: #Predicate { $0.isCurrent }))) ?? []
            plans.first?.advance(past: name)
        }
        try? context.save()
        summary = workout

        let start = workout.startedAt ?? workout.date
        Task {
            let saved = await HealthService.shared.saveStrengthWorkout(start: start, end: end)
            workout.savedToHealth = saved
            try? context.save()
        }
    }
}

// MARK: - Before START

/// Set by a "Start a workout" button outside the Workout page: the page starts one as it opens
/// (the plan's next workout, if a plan is set).
enum StartRequest {
    @MainActor static var pending = false
}

struct StartView: View {
    var onStart: (PlanWorkout?) -> Void

    @Environment(\.showScreen) private var showScreen
    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date, order: .reverse)
    private var workouts: [Workout]
    @Query(filter: #Predicate<Plan> { $0.isCurrent }, sort: \Plan.createdAt, order: .reverse)
    private var plans: [Plan]
    /// Weekly check-in (was "Check-ins" on the plan sketch): last week's numbers, once a week.
    @State private var checkIn: WeekReport?
    /// Gyms (optional): the gym the next workout is at. Only shown once a gym is saved.
    @AppStorage(GymStore.listKey) private var gymsData = Data()
    @AppStorage(GymStore.currentKey) private var currentGym = ""
    @State private var pickingGym = false
    @State private var gymByLocation = false
    /// The workout Start was tapped for, started once the gym is picked.
    @State private var startAfterPick: PlanWorkout?

    /// Sketch "01 Today - Start 2/4/6" (19 Dec): Last workout and Training streak rows under the
    /// header, then at the bottom what today is (Today · exercises · sets, the day's name in
    /// Rounded 64) above Start now. Until a plan is set it says No plan set, which opens Plan.
    var body: some View {
        let streak = Streak(workouts: workouts)
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "Workout")

            if let last = workouts.first {
                NavigationLink {
                    WorkoutSummaryView(workout: last, style: .detail)
                } label: {
                    InfoRow(label: "Last workout",
                            value: last.date.daysAgoText.lowercased() == "today" ? "Today" : last.date.daysAgoText,
                            detail: Self.lastDetail(last))
                }
                .buttonStyle(.plain)
                .padding(.top, 23)

                Button { showScreen(.history) } label: {
                    InfoRow(label: "Training streak",
                            value: streak.weeks == 1 ? "1 week" : "\(streak.weeks) weeks",
                            detail: "\(streak.workouts) \(streak.workouts == 1 ? "workout" : "workouts"), \(streak.time)")
                }
                .buttonStyle(.plain)
                .padding(.top, 32)
            } else {
                NavigationLink {
                    ImportView()
                } label: {
                    InfoRow(label: "No workouts yet", value: "Import training data",
                            detail: "Bring in your FitNotes 2 history")
                }
                .buttonStyle(.plain)
                .padding(.top, 23)
            }

            Spacer(minLength: 24)

            if let plan = plans.first, let next = plan.next {
                planned(plan: plan, next: next)
            } else {
                // Sketch "01 Today - Start 5": with no plan, today invites setting one up.
                Button { showScreen(.plan) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Today").type(.rounded(16))
                        Text("No plan set")
                            .type(.rounded(32))
                            .padding(.top, 16)
                        Text("Tap to set up a plan")
                            .type(.rounded(12))
                            .padding(.top, 8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button("Start a workout") { start(nil) }
                    .buttonStyle(PillButtonStyle.large)
                    .padding(.top, 68)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.bottomInset)
        .ignoresSafeArea(edges: .bottom)
        .background(Theme.background.ignoresSafeArea())
        .figmaOverlay("today")
        .overlay {
            if let report = checkIn {
                CheckInCard(report: report) { checkIn = nil }
            }
            if pickingGym {
                ChoiceCard(title: "Where are you?",
                           options: GymStore.gyms.map { gym in
                               ChoiceCard.Option(title: gym.name) { pick(gym.id.uuidString) }
                           } + [ChoiceCard.Option(title: "No gym") { pick("") }],
                           subtitle: "Uses that gym's plates and exercises") {
                    pickingGym = false
                }
            }
        }
        .task {
            // At a saved gym's place: pick it (only with location already allowed).
            if let gym = await GymLocator.shared.gymHere(), gym.id.uuidString != currentGym {
                currentGym = gym.id.uuidString
                gymByLocation = true
            }
        }
        .onAppear {
            if StartRequest.pending {
                StartRequest.pending = false
                start(plans.first?.next)
                return
            }
            // Parked by Gorm (19/20 Dec) until the check-in card is designed.
            guard CheckIn.enabled, checkIn == nil, CheckIn.isDue() else { return }
            if let report = WeekReport.lastWeek(workouts: workouts, plan: plans.first) {
                checkIn = report
            } else {
                CheckIn.markSeen()
            }
        }
    }

    /// Sketches "01 Today - Start 2/4/6": Today with the workout's exercises (x 139) and sets
    /// (right), its name in Rounded 64 (long names wrap), Start now. On a rest day by the plan's
    /// cadence: "Rest day" and "Workout anyway", which starts the next workout all the same.
    @ViewBuilder private func planned(plan: Plan, next: PlanWorkout) -> some View {
        let dates = workouts.map(\.date)
        let rest = plan.isRestDay(workouts: dates)
        // With a plan the block is plain text (Gorm, 20 Dec); on a rest day it says when the
        // next workout is due.
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Text("Today").type(.rounded(16))
                if rest {
                    Text("Next workout \(Cadence.dayText(plan.nextTrainingDay(workouts: dates)))")
                        .type(.rounded(16))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    Text("\(next.items.count) exercises").type(.rounded(16))
                        .padding(.leading, 123)
                    Text("\(next.setCount) sets").type(.rounded(16))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            Text(rest ? "Rest day" : next.name)
                .type(.rounded(64))
                .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Button(rest ? "Workout anyway" : "Start now") { start(next) }
            .buttonStyle(PillButtonStyle.large)
            .padding(.top, 60)
    }

    /// Gorm (28 Dec): no Gym row on this page. With gyms saved, Start asks "Where are you?"
    /// (check-in) unless your location already picked one; without gyms it just starts.
    private func start(_ next: PlanWorkout?) {
        let hasGyms = !((try? JSONDecoder().decode([Gym].self, from: gymsData)) ?? []).isEmpty
        if hasGyms && !gymByLocation {
            startAfterPick = next
            pickingGym = true
        } else {
            onStart(next)
        }
    }

    private func pick(_ gymID: String) {
        currentGym = gymID
        gymByLocation = false
        pickingGym = false
        onStart(startAfterPick)
        startAfterPick = nil
    }

    /// "6 exercises, 24 sets, 53min"
    private static func lastDetail(_ w: Workout) -> String {
        let sets = w.sets.filter(\.isDone).count
        var parts = ["\(w.groups.count) \(w.groups.count == 1 ? "exercise" : "exercises")",
                     "\(sets) \(sets == 1 ? "set" : "sets")"]
        if let d = w.duration {
            // Same format as the streak row: "4h 15min", or "53min" under an hour.
            let m = Int(d / 60)
            parts.append(m >= 60 ? "\(m / 60)h \(m % 60)min" : "\(m)min")
        }
        return parts.joined(separator: ", ")
    }
}

/// Rounded 12 label, Mono 16 value 16 pt below, Rounded 12 detail 8 pt below that, and a 24 pt
/// arrow on the right level with the value (sketch "01 Today - Start 2").
struct InfoRow: View {
    let label: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).type(.rounded(12))
            HStack(spacing: 0) {
                Text(value).type(.mono(16))
                Spacer(minLength: 8)
                IconView(.arrowRight, size: 24)
            }
            .frame(height: 16)
            .padding(.top, 16)
            Text(detail).type(.rounded(12)).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Big number with an arrow, and a row of small labels 24 pt under it.
struct BigStat: View {
    let value: String
    /// Three labels: left, middle (at Figma x 139) and right.
    let labels: [String]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(value)
                .type(.rounded(64))
                .minimumScaleFactor(0.6)
                .padding(.trailing, 56)
            IconView(.arrowRight)
                .trailing(0, 15)
            HStack(spacing: 0) {
                Text(labels.first ?? "")
                    .frame(width: 123, alignment: .leading)
                if labels.count > 1 { Text(labels[1]) }
                Spacer(minLength: 0)
                if labels.count > 2 { Text(labels[2]) }
            }
            .type(.rounded(16))
            .padding(.top, 88)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Weeks in a row with at least one workout, counted back from this week.
/// A week without a workout yet doesn't break the streak until it's over.
struct Streak {
    var weeks = 0
    var workouts = 0
    var seconds: TimeInterval = 0

    init(workouts all: [Workout], now: Date = .now, calendar: Calendar = .current) {
        func weekStart(_ date: Date) -> Date {
            calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        }
        let trained = Set(all.map { weekStart($0.date) })
        var week = weekStart(now)
        if !trained.contains(week) {
            week = calendar.date(byAdding: .weekOfYear, value: -1, to: week) ?? week
        }
        var first = week
        while trained.contains(week) {
            weeks += 1
            first = week
            week = calendar.date(byAdding: .weekOfYear, value: -1, to: week) ?? week
        }
        guard weeks > 0 else { return }
        let inStreak = all.filter { $0.date >= first }
        workouts = inStreak.count
        seconds = inStreak.compactMap(\.duration).reduce(0, +)
    }

    /// "45h 32min"
    var time: String {
        let minutes = Int(seconds / 60)
        return "\(minutes / 60)h \(minutes % 60)min"
    }
}

extension Date {
    /// "Today", "Yesterday", "2 days ago"
    var daysAgoText: String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: self),
                                           to: calendar.startOfDay(for: .now)).day ?? 0
        switch days {
        case ..<1: return "Today"
        case 1: return "Yesterday"
        default: return "\(days) days ago"
        }
    }
}

// MARK: - After FINISH

/// Figma "04 Workout done 2": totals, new records, exercises and a note,
/// in a column from x 48 to 345 with 0.5 pt lines between the sections.
/// Figma "04 Workout done 1" (style .summary, after Finish) and "08 Workout detail 1"
/// (style .detail, from History: back arrow, the date as title, start and end times).
struct WorkoutSummaryView: View {
    enum Style { case summary, detail }

    @Bindable var workout: Workout
    var style: Style = .summary
    @Environment(\.dismiss) private var dismiss
    @State private var editingNote = false
    /// The Health save had its chance (it runs right after ending); after that "Saving…" would lie.
    @State private var healthWaited = false
    /// Detail page in edit mode: exercise rows open the logger, Delete workout shows.
    @State private var fixing = false
    @State private var confirmDelete = false
    @Environment(\.modelContext) private var context

    /// Saved, Not allowed (switched off in Health), Not connected (never asked), Saving…, Not saved.
    private var healthText: String {
        if workout.savedToHealth { return "Saved" }
        switch HealthService.shared.status {
        case .sharingDenied: return "Not allowed"
        case .notDetermined: return "Not connected"
        default: return healthWaited ? "Not saved" : "Saving…"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if style == .summary {
                    ScreenHeader(title: "Summary") {
                        IconButton(.close, label: "Close") { dismiss() }
                    }
                } else {
                    // 28 Dec run-through: a finished workout can be fixed (pencil) or deleted.
                    // Gorm (28 Dec): no back + X together. In edit mode the arrow leaves edit mode,
                    // and Save / Delete workout sit at the bottom.
                    ScreenHeader(leading: {
                        if fixing {
                            IconButton(.arrowLeft, label: "Done") { withAnimation(CardMotion.open) { fixing = false } }
                        } else {
                            BackButton()
                        }
                    }, trailing: {
                        if !fixing {
                            IconButton(.edit, label: "Edit workout") { withAnimation(CardMotion.open) { fixing = true } }
                        }
                    })
                }
            }
            .padding(.horizontal, Theme.margin)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if style == .detail {
                        // Mono 32 date 24 pt under the line, the year in Rounded 16 on the right.
                        HStack(alignment: .top, spacing: 0) {
                            Text(workout.date.werksWeekday)
                                .type(.mono(32))
                            Spacer(minLength: 8)
                            // Date rule (28 Dec): the year only for earlier years.
                            if !Calendar.current.isDate(workout.date, equalTo: .now, toGranularity: .year) {
                                Text(workout.date.formatted(.dateTime.year())).type(.rounded(16))
                                    .padding(.top, 5)
                            }
                        }
                        .padding(.top, 24)
                    }
                    VStack(spacing: 8) {
                        if style == .detail {
                            if let start = workout.startedAt {
                                totalRow("Started", start.formatted(date: .omitted, time: .shortened))
                            }
                            if let end = workout.finishedAt {
                                totalRow("Ended", end.formatted(date: .omitted, time: .shortened))
                            }
                        }
                        if let gym = workout.gymName {
                            totalRow("Gym", gym)
                        }
                        if workout.duration != nil || style == .summary {
                            totalRow("Duration", Duration.seconds(workout.duration ?? 0).hoursMinutes)
                        }
                        totalRow("Exercises", "\(workout.groups.count)")
                        totalRow("Sets done", "\(workout.sets.filter(\.isDone).count)")
                        totalRow("Volume", "\(workout.volume.grouped)kg")
                        if style == .summary {
                            totalRow("Apple Health", healthText)
                        }
                    }
                    .padding(.top, style == .summary ? 15 : 23)
                    .padding(.bottom, 24)

                    let records = personalRecords
                    if !records.isEmpty {
                        Hairline()
                        section("New record", icon: .star) {
                            VStack(alignment: .leading, spacing: 24) {
                                ForEach(records, id: \.name) { record in
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(record.name.uppercased()).type(.mono(16))
                                        HStack(spacing: 0) {
                                            Text("EST. 1RM").type(.rounded(16))
                                            Spacer(minLength: 0)
                                            Text("\(record.oneRepMax.clean)kg").type(.mono(16))
                                        }
                                    }
                                }
                            }
                            .padding(.top, 12)
                            .padding(.bottom, 24)
                        }
                    }

                    Hairline()
                    section("Exercises") {
                        VStack(alignment: .leading, spacing: 24) {
                            ForEach(workout.groups) { group in
                                // Each exercise opens its info page (Gorm, 19/20 Dec), in the summary too.
                                NavigationLink {
                                    if fixing {
                                        ExerciseLogView(workout: workout, exercise: group.exercise,
                                                        variant: group.variant, onEndWorkout: {})
                                    } else {
                                        ExerciseDetailView(exercise: group.exercise, startVariant: group.variant?.name)
                                    }
                                } label: {
                                    groupRow(group)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 30)
                        .padding(.bottom, 32)
                    }

                    // Gorm (28 Dec): a past workout in History doesn't offer "add a note"; the note
                    // shows read-only, and adding/editing happens in edit mode (pencil).
                    let notesEditable = style != .detail || fixing
                    if notesEditable || !workout.notes.isEmpty {
                    Hairline()
                    section("Notes") {
                        Button {
                            editingNote = true
                        } label: {
                            HStack(spacing: 0) {
                                Text(workout.notes.isEmpty ? "How was the session?" : workout.notes)
                                    .type(.rounded(16))
                                Spacer(minLength: 8)
                                if notesEditable {
                                    IconView(workout.notes.isEmpty ? .commentAdd : .comment, size: 16)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!notesEditable)
                        .padding(.top, 16)
                        .padding(.bottom, 32)
                    }
                    }

                    Hairline()
                    Text("Labor omnia vincit")
                        .type(.rounded(12))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 15.5)
                }
                .padding(.horizontal, 48)
                .padding(.bottom, fixing ? 140 : 32)
            }
            .scrollFade()
        }
        .overlay(alignment: .bottom) {
            if fixing {
                // Floating pills: the page fades out behind them (BottomFade), never shows through.
                VStack(spacing: 8) {
                    Button("Save") { withAnimation(CardMotion.open) { fixing = false } }
                        .buttonStyle(PillButtonStyle())
                    Button("Delete workout") { confirmDelete = true }
                        .buttonStyle(PillButtonStyle.secondary)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, Theme.bottomInset)
                .background(alignment: .top) {
                    VStack(spacing: 0) {
                        BottomFade()
                        Theme.background
                    }
                    .padding(.top, -66)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .foregroundStyle(Theme.ink)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .figmaOverlay(style == .summary ? "summary" : "workout-detail")
        .task {
            guard style == .summary, !workout.savedToHealth else { return }
            try? await Task.sleep(for: .seconds(6))
            healthWaited = true
        }
        .overlay {
            if editingNote {
                NotesCard(text: workout.notes) { workout.notes = $0 } onClosed: { editingNote = false }
            }
            if confirmDelete {
                let count = workout.sets.filter(\.isDone).count
                ConfirmCard(title: "Delete workout",
                            message: "This workout and its \(count) \(count == 1 ? "set" : "sets") are deleted from History and your records. It stays in Apple Health if it was saved there.",
                            action: "Delete") {
                    confirmDelete = false
                    // Leave the page first: it reads the workout while it slides away.
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        context.delete(workout)
                        try? context.save()
                    }
                } onCancel: { confirmDelete = false }
            }
        }
    }

    /// Rounded 16 label, Mono 16 value ending at x 345; rows 24 pt apart.
    private func totalRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 0) {
            Text(label).type(.rounded(16))
            Spacer(minLength: 0)
            Text(value).type(.mono(16))
        }
    }

    /// Rounded 12 section label 15.5 pt under the line, with an optional 16 pt icon on the right.
    /// One exercise: name with trend arrow, its sets, then numbered set notes.
    private func groupRow(_ group: ExerciseGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                GroupDot(group: group.exercise.category?.name)
                Text(group.title.uppercased())
                    .type(.mono(16))
                    .padding(.leading, 12)
                Spacer(minLength: 8)
                // Opens the exercise's info page (Gorm, 20 Dec: no trend arrows).
                IconView(.arrowRight, size: 16)
            }
            let done = group.sets.filter(\.isDone)
            Text(done.map(\.summary).joined(separator: ", "))
                .type(.rounded(12))
                .padding(.leading, 25)
            // The exercise's own note comes first, without a number.
            if let note = workout.note(for: group.exercise, variant: group.variant) {
                noteLine(note.text, hasPicture: note.photo != nil)
            }
            // Set notes (sketch "04 Workout done 4"): "1. Pain in left shoulder",
            // numbered by the set they were added on.
            ForEach(Array(done.enumerated()), id: \.element.persistentModelID) { index, set in
                if set.hasNote {
                    noteLine("\(index + 1). " + (set.notes.isEmpty ? "Picture" : set.notes),
                             hasPicture: set.notePhoto != nil)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func noteLine(_ text: String, hasPicture: Bool) -> some View {
        HStack(spacing: 8) {
            Text(text.isEmpty ? "Picture" : text).type(.rounded(12))
            if hasPicture { IconView(.image, size: 16).accessibilityLabel("Has a picture") }
        }
        .padding(.leading, 25)
        .padding(.top, 3)
    }

    private func section<Content: View>(_ title: String, icon: AppIcon? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(title).type(.rounded(12))
                Spacer(minLength: 0)
                if let icon { IconView(icon, size: 16) }
            }
            .frame(height: 12)
            .padding(.top, 15.5)
            content()
        }
    }

    private struct Record {
        let name: String
        let oneRepMax: Double
    }

    /// Exercises where today's best estimated 1RM beats every earlier day.
    private var personalRecords: [Record] {
        workout.groups.compactMap { group in
            let best = group.sets.filter(\.isDone).map(\.estimatedOneRepMax).max() ?? 0
            let before = group.exercise.bestOneRepMax(variant: group.variant, before: workout.date)
            guard best > 0, before > 0, best > before else { return nil }
            return Record(name: group.title, oneRepMax: best)
        }
    }
}

extension Duration {
    /// "1h 04m"
    var hoursMinutes: String {
        let minutes = Int(components.seconds / 60)
        return "\(minutes / 60)h " + String(format: "%02dm", minutes % 60)
    }
}

// MARK: - Add notes (Figma "04 Workout done 3")

/// Sage card at y 192 (361 × 288): ADD NOTES with an X, a bordered 93 pt text field and a Save
/// pill. Opens like the other cards; the page behind fades to 30 %.
struct NotesCard: View {
    var title = "Add notes"
    var placeholder = "How was the session?"
    let text: String
    /// Pill label ("Save and use" when naming a split).
    var action = "Save"
    /// One-line field (56 pt) for a name instead of the 93 pt note field.
    var singleLine = false
    var onSave: (String) -> Void
    var onClosed: () -> Void

    @State private var draft = ""
    @State private var shown = false
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(title.uppercased())
                        .type(.mono(16))
                    Spacer(minLength: 8)
                    // Figma: 40 pt X centred on the title, 20 pt in from the card's right edge.
                    IconButton(.close, label: "Close") { close() }
                        .padding(.trailing, -12)
                }
                .frame(height: 16)
                .buildIn(0, shown: shown)

                field
                    .font(Theme.rounded(16)).tracking(0.16)
                    .tint(Theme.accent)
                    .focused($focused)
                    .padding(16)
                    .frame(height: singleLine ? 56 : 93, alignment: singleLine ? .leading : .topLeading)
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.ink, lineWidth: 1))
                    .padding(.top, 35)
                    .buildIn(1, shown: shown)

                Button(action) {
                    onSave(draft)
                    close()
                }
                .buttonStyle(CardPillStyle())
                .padding(.top, 16)
                .buildIn(2, shown: shown)
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Theme.ink)
            .background(Theme.sage, in: RoundedRectangle(cornerRadius: 40))
            .cardOutline(cornerRadius: 40)
            .cardShadow(shown)
            .scaleEffect(shown ? 1 : 0.94, anchor: .top)
            .offset(y: shown ? 0 : 24)
            .opacity(shown ? 1 : 0)
            .padding(.horizontal, Theme.margin)
            .padding(.top, 192 - Theme.safeTop)
        }
        .onAppear {
            draft = text
            withAnimation(CardMotion.open) { shown = true }
            focused = true
        }
    }

    @ViewBuilder private var field: some View {
        let prompt = Text(placeholder).foregroundStyle(Theme.ink.opacity(0.4))
        if singleLine {
            TextField("", text: $draft, prompt: prompt)
                .lineLimit(1)
                .submitLabel(.done)
        } else {
            TextField("", text: $draft, prompt: prompt, axis: .vertical)
                .lineLimit(3...)
        }
    }

    private func close() {
        focused = false
        withAnimation(CardMotion.close) { shown = false } completion: { onClosed() }
    }
}
