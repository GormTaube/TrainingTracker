import SwiftUI
import SwiftData

/// Home (Gorm, 29 Dec: the workout got its own page). While a workout runs, Home sums it up and
/// opens it; the workout page itself slides in on top.
struct TodayView: View {
    @Binding var workoutOpen: Bool
    @Environment(\.modelContext) private var context
    @Environment(RestTimer.self) private var restTimer
    @Query(filter: #Predicate<Workout> { $0.isActive }, sort: \Workout.date, order: .reverse)
    private var active: [Workout]
    @State private var summary: Workout?
    /// The workout whose summary was just closed: Apple Health is asked about once, after the first.
    @State private var finished: Workout?
    @State private var askHealth = false
    /// Called off while it slides away; deleted once it's gone.
    @State private var cancelled: PersistentIdentifier?
    @Environment(\.openMenu) private var openMenu

    var body: some View {
        NavigationStack {
            ZStack {
                Group {
                    if let workout = active.first, workout.persistentModelID != cancelled {
                        WorkoutHomeView(workout: workout) {
                            withAnimation(CardMotion.push) { workoutOpen = true }
                        }
                    } else {
                        StartView(onStart: start)
                    }
                }
                .pushedBack(workoutOpen && !active.isEmpty)

                if workoutOpen, let workout = active.first {
                    ActiveWorkoutView(workout: workout, onCancel: { cancel(workout) }, onFinish: { finish(workout) })
                        .pushedIn()
                        .zIndex(1)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        // Ended or discarded: the next workout starts from Home again.
        .onChange(of: active.isEmpty) { _, none in
            if none { workoutOpen = false }
        }
        .background {
            Color.clear.fullScreenCover(isPresented: $askHealth) { HealthAskView(workout: finished) }
        }
        .fullScreenCover(item: $summary) {
            if finished != nil, HealthAskView.isDue { askHealth = true }
        } content: { workout in
            // In a stack so an exercise row can open its info page.
            NavigationStack {
                WorkoutSummaryView(workout: workout)
                    .toolbar(.hidden, for: .navigationBar)
            }
            // The summary is a full-screen cover, above the app's menu layer: a menu button in
            // here (an exercise page opened from the summary) would open the menu hidden
            // behind it. Close the summary first, then open the menu.
            .environment(\.openMenu) {
                finished = nil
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
        withAnimation(CardMotion.push) { workoutOpen = true }
    }

    /// The X on the add-exercise sheet of a workout just started: Home slides back with the
    /// Start button, and the empty workout is thrown away.
    private func cancel(_ workout: Workout) {
        withAnimation(CardMotion.push) {
            cancelled = workout.persistentModelID
            workoutOpen = false
        } completion: {
            context.delete(workout)
            try? context.save()
        }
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
        finished = workout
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

/// Set by a "Start a workout" button outside Home: Home starts one as it opens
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
    @AppStorage(GymStore.currentKey) private var currentGym = ""
    /// "Choose another": the plan's other workouts, or one without the plan.
    @State private var choosing = false

    /// Gorm's "00 Home" drawings (29 Dec): the WERKS header, the hares, then the rows, and at the
    /// bottom what today is above Start a workout. The rows hang from the bottom, so a long workout
    /// name lifts them and the hares shrink to the room left.
    var body: some View {
        let plan = plans.first
        let next = plan?.next
        VStack(alignment: .leading, spacing: 0) {
            HomeHeader()
            HomeHares()

            Group {
                if workouts.isEmpty {
                    if next == nil {
                        Text("Log your sets, follow a plan and see what you lift grow.")
                            .paragraph(.rounded(16))
                            .padding(.bottom, 24)
                    }
                    importRow
                    if next == nil {
                        planRow
                            .padding(.top, 32)
                            .padding(.bottom, 175)
                    }
                } else {
                    historyRows
                }
            }
            .padding(.horizontal, 32)

            if let plan, let next {
                planned(plan: plan, next: next)
            } else if !workouts.isEmpty {
                noPlan
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(edges: .bottom)
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if workouts.isEmpty && next == nil {
                Button("Start a workout") { onStart(nil) }
                    .buttonStyle(PillButtonStyle(height: 56))
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, Theme.bottomInset)
                    .ignoresSafeArea(edges: .bottom)
            }
        }
        .overlay {
            if let report = checkIn {
                CheckInCard(report: report) { checkIn = nil }
            }
            if choosing, let plan, let next {
                ChoiceCard(title: "Choose another",
                           options: otherWorkouts(plan, next: next),
                           subtitle: "\(next.name) stays next in your plan") {
                    choosing = false
                }
            }
        }
        .task {
            // At a saved gym's place: pick it (only with location already allowed).
            if let gym = await GymLocator.shared.gymHere(), gym.id.uuidString != currentGym {
                currentGym = gym.id.uuidString
            }
        }
        .onAppear {
            if StartRequest.pending {
                StartRequest.pending = false
                onStart(plans.first?.next)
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

    @ViewBuilder private var historyRows: some View {
        let streak = Streak(workouts: workouts)
        if let last = workouts.first {
            NavigationLink {
                WorkoutSummaryView(workout: last, style: .detail)
            } label: {
                InfoRow(label: "Last workout", value: last.date.daysAgoText, detail: Self.lastDetail(last))
            }
            .buttonStyle(.plain)
        }
        Button { showScreen(.history) } label: {
            InfoRow(label: "Training streak",
                    value: streak.weeks == 1 ? "1 week" : "\(streak.weeks) weeks",
                    detail: "\(streak.workouts) \(streak.workouts == 1 ? "workout" : "workouts"), \(streak.time)")
        }
        .buttonStyle(.plain)
        .padding(.top, 32)
    }

    private var importRow: some View {
        NavigationLink {
            ImportView()
        } label: {
            InfoRow(label: "Have a history?", value: "Import training data", detail: "CSV-format import")
        }
        .buttonStyle(.plain)
    }

    private var planRow: some View {
        Button { showScreen(.plan) } label: {
            InfoRow(label: "Want a program?", value: "Set up a plan",
                    detail: "Pick a split and WERKS sets your starting weights and gives you workouts to follow.",
                    wraps: true)
        }
        .buttonStyle(.plain)
    }

    /// "00 Home - No Plan": the line at y 610, then an invitation that opens Plan.
    @ViewBuilder private var noPlan: some View {
        Hairline().padding(.top, 25)
        Button { showScreen(.plan) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text("Today").type(.rounded(16))
                Text("No plan set").type(.rounded(32)).padding(.top, 16)
                Text("Set a plan to get going").type(.rounded(12)).padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 23.5)
        Button("Start a workout") { onStart(nil) }
            .buttonStyle(PillButtonStyle(height: 56))
            .padding(.top, 62)
    }

    /// "00 Home - Plan": Today with the workout's exercises (x 139) and sets (right), then its name
    /// in Rounded 64, 64 pt a line, three lines at most. On a rest day by the plan's cadence:
    /// "Rest day" and "Workout anyway", which starts the next workout all the same.
    @ViewBuilder private func planned(plan: Plan, next: PlanWorkout) -> some View {
        let dates = workouts.map(\.date)
        let rest = plan.isRestDay(workouts: dates)
        let lines = BigName.lines(rest ? "Rest day" : next.name)
        Hairline().padding(.top, 25)
        ZStack(alignment: .topLeading) {
            Text("Today").type(.rounded(16))
            if rest {
                Text("Next workout \(Cadence.dayText(plan.nextTrainingDay(workouts: dates)))")
                    .type(.rounded(16))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Text(next.items.count == 1 ? "1 exercise" : "\(next.items.count) exercises")
                    .type(.rounded(16))
                    .padding(.leading, 123)
                Text(next.setCount == 1 ? "1 set" : "\(next.setCount) sets")
                    .type(.rounded(16))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.top, 23.5)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).type(.rounded(64)).minimumScaleFactor(0.5)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.top, 14)

        Button(rest ? "Workout anyway" : "Start a workout") { onStart(next) }
            .buttonStyle(PillButtonStyle(height: 56))
            .padding(.top, 28)
        // Gorm (29 Dec): another of the plan's workouts, or a free one, without stopping the plan.
        Button("Choose another") { choosing = true }
            .buttonStyle(PillButtonStyle(background: .clear, foreground: Theme.ink, height: 56, outlined: true))
            .padding(.top, 8)
    }

    private func otherWorkouts(_ plan: Plan, next: PlanWorkout) -> [ChoiceCard.Option] {
        plan.orderedWorkouts
            .filter { $0.persistentModelID != next.persistentModelID && !$0.items.isEmpty }
            .map { workout in
                ChoiceCard.Option(title: workout.name) {
                    choosing = false
                    onStart(workout)
                }
            }
            + [ChoiceCard.Option(title: "Free workout") {
                choosing = false
                onStart(nil)
            }]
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

// MARK: - Home parts

/// Home's header: WERKS and the tagline where other pages have their title. Hidden until the
/// splash has landed on it.
struct HomeHeader: View {
    var body: some View {
        let stage = SplashStage.shared
        ScreenHeader(leading: {
            WerksTitle()
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.title = $0 }
                .opacity(stage.landed ? 1 : 0)
        }, trailing: { MenuButton() })
        // So nobody logs a real workout in the dummy data by mistake.
        .overlay(alignment: .bottom) {
            if DemoData.isOn {
                Text("Dummy data").type(.rounded(12)).offset(y: 28)
            }
        }
    }
}

/// Gorm's sage hares, centred in the room between the header and the rows: 172 pt wide with a
/// one-line workout name, 134 pt with three lines. Without room for them they step aside.
struct HomeHares: View {
    var body: some View {
        GeometryReader { proxy in
            let stage = SplashStage.shared
            let room = proxy.size.height
            let scale = min(0.531, max(0.25, min((room - 12) / 404, 0.413 + (room - 179) * 0.118 / 128)))
            Image("hares")
                .resizable()
                .frame(width: 324 * scale, height: 404 * scale)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.hares = $0 }
                .opacity(stage.landed && room > 90 ? 1 : 0)
                .position(x: proxy.size.width / 2, y: room / 2 - 2)
        }
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

/// Breaks a workout name into Rounded 64 lines that fill the page, three at most, so the lines sit
/// 64 pt apart as in Figma (the system's own spacing is wider).
enum BigName {
    @MainActor static func lines(_ name: String) -> [String] {
        let width = UIScreen.main.bounds.width - 2 * Theme.margin
        let base = UIFont.systemFont(ofSize: 64, weight: .light)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 64) } ?? base
        func fits(_ text: String) -> Bool {
            (text as NSString).size(withAttributes: [.font: font]).width <= width
        }
        var lines: [String] = []
        for word in name.split(separator: " ").map(String.init) {
            if let last = lines.last, lines.count == 3 || fits(last + " " + word) {
                lines[lines.count - 1] = last + " " + word
            } else {
                lines.append(word)
            }
        }
        return lines.isEmpty ? [name] : lines
    }
}

/// "00 Home - Exercise Ongoing": the running workout's name, what's logged (ink) and what's left
/// (30 %), and its timer. The block and the pill both open the workout.
struct WorkoutHomeView: View {
    let workout: Workout
    var onOpen: () -> Void

    private static let maxRows = 12

    var body: some View {
        let groups = workout.groups
        VStack(spacing: 0) {
            HomeHeader()
            HomeHares()
            VStack(alignment: .leading, spacing: 0) {
                Text("Workout in progress").type(.rounded(16))
                Text(workout.shownName).type(.mono(32))
                    .minimumScaleFactor(0.55)
                    .padding(.top, 16)
                Text(countText(groups)).type(.rounded(12))
                    .padding(.top, 7)
                rows(groups)
                    .padding(.top, 32)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, minHeight: 369, maxHeight: 369, alignment: .topLeading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the workout")
            Button(action: onOpen) {
                WorkoutPill(start: workout.startedAt ?? workout.date)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open the workout")
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.bottomInset)
        .ignoresSafeArea(edges: .bottom)
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            // "Start a workout" elsewhere while one is running: go to that one.
            if StartRequest.pending {
                StartRequest.pending = false
                onOpen()
            }
        }
    }

    /// "6 exercises, 24 sets": the whole planned workout, or what's logged so far without a plan.
    private func countText(_ groups: [ExerciseGroup]) -> String {
        if groups.isEmpty { return "No exercises yet" }
        let sets = workout.planWorkoutName == nil ? workout.sets.filter(\.isDone).count : workout.sets.count
        let first = groups.count == 1 ? "1 exercise" : "\(groups.count) exercises"
        return first + ", " + (sets == 1 ? "1 set" : "\(sets) sets")
    }

    @ViewBuilder private func rows(_ groups: [ExerciseGroup]) -> some View {
        let shown = groups.count > Self.maxRows ? Array(groups.prefix(Self.maxRows - 1)) : groups
        VStack(alignment: .leading, spacing: 8) {
            ForEach(shown) { group in
                row(group)
            }
            if groups.count > shown.count {
                Text("and \(groups.count - shown.count) more").type(.rounded(12))
                    .opacity(0.6)
                    .padding(.leading, 20)
            }
        }
    }

    private func row(_ group: ExerciseGroup) -> some View {
        let working = group.sets.filter { !$0.isWarmup }
        let done = working.filter(\.isDone)
        let counted = done.isEmpty ? working : done
        return HStack(spacing: 8) {
            GroupDot(group: group.exercise.category?.name)
            Text(group.title).type(.rounded(12))
            Spacer(minLength: 8)
            if let last = counted.last {
                Text("\(counted.count) × \(last.reps)").type(.rounded(12))
            }
        }
        .frame(height: 12)
        .opacity(done.isEmpty ? 0.3 : 1)
    }
}

/// Rounded 12 label, Mono 16 value 16 pt below, Rounded 12 detail 8 pt below that, and a 24 pt
/// arrow on the right level with the value (sketch "01 Today - Start 2").
struct InfoRow: View {
    let label: String
    let value: String
    let detail: String
    /// The detail may run over two lines (Home's "Set up a plan").
    var wraps = false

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
            Group {
                if wraps {
                    Text(detail).paragraph(.rounded(12))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 264, alignment: .leading)
                } else {
                    Text(detail).type(.rounded(12))
                }
            }
            .padding(.top, 8)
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
    /// The workout as it was when the pen was tapped, for "Don't save".
    @State private var before: WorkoutSnapshot?
    @State private var asking = false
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
                            IconButton(.arrowLeft, label: "Back") {
                                if before?.differs(from: workout) == true { asking = true } else { stopFixing() }
                            }
                        } else {
                            BackButton()
                        }
                    }, trailing: {
                        if !fixing {
                            IconButton(.edit, label: "Edit workout") {
                                before = WorkoutSnapshot(workout)
                                withAnimation(CardMotion.open) { fixing = true }
                            }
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
                                        let shown = ExerciseName(title: record.name)
                                        Text(shown.base.uppercased()).type(.mono(16))
                                        if let detail = shown.detail { Text(detail).type(.rounded(12)) }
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
                    Button("Save") {
                        try? context.save()
                        stopFixing()
                    }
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
            if asking {
                SaveChangesCard(message: "The changes to this workout aren’t saved yet.") {
                    asking = false
                    try? context.save()
                    stopFixing()
                } onDrop: {
                    asking = false
                    before?.restore(workout, in: context)
                    stopFixing()
                } onStay: { asking = false }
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
    private func stopFixing() {
        before = nil
        withAnimation(CardMotion.open) { fixing = false }
    }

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
                Text(group.shown.base.uppercased())
                    .type(.mono(16))
                    .padding(.leading, 12)
                Spacer(minLength: 8)
                // Opens the exercise's info page (Gorm, 20 Dec: no trend arrows).
                IconView(.arrowRight, size: 16)
            }
            if let detail = group.shown.detail {
                Text(detail).type(.rounded(12)).padding(.leading, 25)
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
            // An estimate from the added weight alone says nothing about a pull-up.
            guard group.exercise.kind != .bodyweightReps else { return nil }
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
                // A stray tap doesn't throw away what was written.
                .onTapGesture { if draft == text { close() } else { focused = false } }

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
