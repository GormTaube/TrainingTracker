import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(RestTimer.self) private var restTimer
    @Query(filter: #Predicate<Workout> { $0.isActive }, sort: \Workout.date, order: .reverse)
    private var active: [Workout]
    @State private var summary: Workout?

    var body: some View {
        NavigationStack {
            if let workout = active.first {
                ActiveWorkoutView(workout: workout) { finish(workout) }
                    .navigationTitle("Today")
                    .menuToolbar()
            } else {
                StartView(onStart: start)
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        .sheet(item: $summary) { WorkoutSummaryView(workout: $0) }
    }

    private func start() {
        let now = Date()
        context.insert(Workout(date: now, startedAt: now, isActive: true))
        try? context.save()
    }

    private func finish(_ workout: Workout) {
        let end = Date()
        workout.finishedAt = end
        workout.isActive = false
        try? context.save()
        restTimer.stop()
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

struct StartView: View {
    var onStart: () -> Void

    @Environment(\.showScreen) private var showScreen
    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date, order: .reverse)
    private var workouts: [Workout]

    var body: some View {
        let streak = Streak(workouts: workouts)
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(title: "Today")

            Spacer()

            if workouts.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    Text("No workouts yet")
                        .font(Theme.rounded(40, weight: .light))
                    Text("Press Start to log your first one, or bring in your FitNotes 2 history.")
                        .font(Theme.label)
                        .foregroundStyle(Theme.secondaryInk)
                    NavigationLink {
                        ImportView()
                    } label: {
                        HStack {
                            Text("Import training data").font(Theme.mono(17))
                            Spacer()
                            Image(systemName: "arrow.right").font(.system(size: 24, weight: .ultraLight))
                        }
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button { showScreen(.history) } label: {
                    BigStat(value: streak.weeks == 1 ? "1 week" : "\(streak.weeks) weeks",
                            labels: ["Your streak",
                                     streak.workouts == 1 ? "1 workout" : "\(streak.workouts) workouts",
                                     streak.time])
                }
                .buttonStyle(.plain)

                Spacer()

                if let last = workouts.first {
                    NavigationLink {
                        WorkoutDetailView(workout: last)
                    } label: {
                        BigStat(value: last.date.daysAgoText,
                                labels: ["Last workout",
                                         last.groups.count == 1 ? "1 exercise" : "\(last.groups.count) exercises",
                                         last.sets.count == 1 ? "1 set" : "\(last.sets.count) sets"])
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            Button("Start", action: onStart)
                .buttonStyle(PillButtonStyle())
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background(Theme.background.ignoresSafeArea())
    }
}

/// Big number with an arrow, and a row of small labels under it.
struct BigStat: View {
    let value: String
    let labels: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(value)
                    .font(Theme.rounded(56, weight: .light))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                Image(systemName: "arrow.right")
                    .font(.system(size: 30, weight: .ultraLight))
            }
            HStack {
                ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                    if index > 0 { Spacer() }
                    Text(label)
                }
            }
            .font(Theme.label)
        }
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

// MARK: - Between START and FINISH

struct ActiveWorkoutView: View {
    @Bindable var workout: Workout
    var onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(RestTimer.self) private var restTimer
    @State private var showPicker = false
    @State private var confirmFinish = false

    var body: some View {
        List {
            Section {
                HStack {
                    Text("Started \((workout.startedAt ?? workout.date).formatted(date: .omitted, time: .shortened))")
                    Spacer()
                    Text(workout.startedAt ?? workout.date, style: .timer)
                        .monospacedDigit()
                        .font(.headline)
                }
            }

            ForEach(workout.groups) { group in
                ExerciseSection(group: group, workout: workout) {
                    restTimer.start(seconds: group.exercise.defaultRestSeconds)
                }
            }

            Section {
                Button {
                    showPicker = true
                } label: {
                    Label("Add exercise", systemImage: "plus")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                RestTimerBar()
                Button {
                    confirmFinish = true
                } label: {
                    Text("FINISH")
                        .font(.title2.weight(.heavy))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.borderedProminent)
                .tint(.primary)
            }
            .padding()
            .background(.bar)
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerView { exercise, variant in add(exercise, variant) }
        }
        .onAppear {
            // Right after START, go straight to choosing a muscle group.
            if workout.sets.isEmpty { showPicker = true }
        }
        .confirmationDialog("Finish workout?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finish and save") { onFinish() }
            Button("Discard workout", role: .destructive) {
                restTimer.stop()
                context.delete(workout)
                try? context.save()
            }
            Button("Keep going", role: .cancel) {}
        }
    }

    /// Adds an exercise with its first set prefilled from today's aim (or last time).
    private func add(_ exercise: Exercise, _ variant: Variant?) {
        let previous = exercise.previousSets(variant: variant, before: workout).first
        let aim = exercise.suggestion(variant: variant, before: workout)
        var weight: Double = previous?.weightKg ?? 0
        if let aim, aim.weightKg > 0 { weight = aim.weightKg }
        let reps: Int = aim?.reps ?? previous?.reps ?? 0
        let set = SetEntry(workout: workout, exercise: exercise, variant: variant, order: workout.nextOrder,
                           weightKg: weight, reps: reps,
                           seconds: previous?.seconds ?? 0, distanceMeters: previous?.distanceMeters ?? 0)
        context.insert(set)
    }
}

struct ExerciseSection: View {
    let group: ExerciseGroup
    let workout: Workout
    var onDone: () -> Void

    @Environment(\.modelContext) private var context

    var body: some View {
        let previous = group.exercise.previousSets(variant: group.variant, before: workout)
        let aim = group.exercise.suggestion(variant: group.variant, before: workout)
        let perSide = group.variant?.isPerSide ?? false
        Section {
            if !previous.isEmpty {
                AimRow(previous: previous, aim: aim, unit: perSide ? "kg/side" : "kg") {
                    if let aim { use(aim) }
                }
            }
            ForEach(Array(group.sets.enumerated()), id: \.element.persistentModelID) { index, set in
                SetRow(set: set,
                       number: index + 1,
                       previous: index < previous.count ? previous[index] : nil,
                       perSide: perSide,
                       onDone: onDone)
            }
            .onDelete { offsets in
                for i in offsets { context.delete(group.sets[i]) }
            }
            Button("Add set") { addSet() }
        } header: {
            Text(group.title)
        }
    }

    /// Fills every set not yet done with the suggested weight and reps.
    private func use(_ aim: Suggestion) {
        for set in group.sets where !set.isDone {
            if aim.weightKg > 0 { set.weightKg = aim.weightKg }
            set.reps = aim.reps
        }
    }

    /// New set copies the last one, so the usual case is just tapping done.
    private func addSet() {
        let last = group.sets.last
        context.insert(SetEntry(workout: workout, exercise: group.exercise, variant: group.variant,
                                order: workout.nextOrder,
                                weightKg: last?.weightKg ?? 0, reps: last?.reps ?? 0,
                                seconds: last?.seconds ?? 0, distanceMeters: last?.distanceMeters ?? 0))
    }
}

/// Last session's sets and today's suggested target for one exercise.
struct AimRow: View {
    let previous: [SetEntry]
    let aim: Suggestion?
    let unit: String
    var onUse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let date = previous.first?.workout?.date {
                HStack(alignment: .firstTextBaseline) {
                    Text("Last · \(date.formatted(.dateTime.day().month()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(previous.map(\.summary).joined(separator: ", "))
                        .font(.caption.weight(.semibold))
                        .multilineTextAlignment(.trailing)
                }
            }
            if let aim {
                HStack(spacing: 8) {
                    Text("AIM")
                        .font(.caption2.weight(.heavy))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .foregroundStyle(Color(.systemBackground))
                        .background(.primary, in: Capsule())
                    Text(aim.weightKg > 0 ? "\(aim.weightKg.clean) \(unit) × \(aim.reps)" : "\(aim.reps) reps")
                        .font(.title3.weight(.bold))
                    if aim.isIncrease {
                        Image(systemName: "arrow.up")
                            .font(.caption.weight(.bold))
                    }
                    Spacer()
                    Button("Use", action: onUse)
                        .buttonStyle(.bordered)
                        .tint(.primary)
                }
                Text(aim.reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct SetRow: View {
    @Bindable var set: SetEntry
    let number: Int
    let previous: SetEntry?
    let perSide: Bool
    var onDone: () -> Void

    var body: some View {
        let kind = set.exercise?.kind ?? .weightReps
        HStack(spacing: 8) {
            Text("\(number)")
                .frame(width: 20)
                .foregroundStyle(.secondary)
            Text(previous?.summary ?? "–")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 70, alignment: .leading)
                .lineLimit(1)

            if kind.usesWeight {
                TextField("0", value: $set.weightKg, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                Text(perSide ? "kg/side" : "kg").font(.caption)
            }
            if kind.usesReps {
                TextField("0", value: $set.reps, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 36)
                Text("reps").font(.caption)
            }
            if kind.usesDistance {
                TextField("0", value: $set.distanceMeters, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                Text("m").font(.caption)
            }
            if kind.usesTime {
                TextField("0", value: $set.seconds, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 44)
                Text("s").font(.caption)
            }

            Spacer(minLength: 0)

            Button {
                set.isDone.toggle()
                if set.isDone {
                    set.completedAt = .now
                    onDone()
                }
            } label: {
                Image(systemName: set.isDone ? "checkmark.square.fill" : "square")
                    .font(.title2)
            }
            .buttonStyle(.plain)
        }
        .textFieldStyle(.roundedBorder)
    }
}

struct RestTimerBar: View {
    @Environment(RestTimer.self) private var timer

    var body: some View {
        if let end = timer.endDate {
            HStack {
                Image(systemName: "timer")
                Text(timerInterval: Date.now...max(end, .now), countsDown: true)
                    .monospacedDigit()
                    .font(.title3.bold())
                Spacer()
                Button("−15") { timer.add(-15) }
                Button("+15") { timer.add(15) }
                Button("Skip") { timer.stop() }
            }
            .buttonStyle(.bordered)
            .tint(.primary)
        }
    }
}

// MARK: - After FINISH

struct WorkoutSummaryView: View {
    let workout: Workout
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Duration", value: Duration.seconds(workout.duration ?? 0)
                        .formatted(.time(pattern: .hourMinute)))
                    LabeledContent("Exercises", value: "\(workout.groups.count)")
                    LabeledContent("Sets done", value: "\(workout.sets.filter(\.isDone).count)")
                    LabeledContent("Volume", value: "\(workout.volume.clean) kg")
                    LabeledContent("Apple Health", value: workout.savedToHealth ? "Saved" : "Saving…")
                }

                let records = personalRecords
                if !records.isEmpty {
                    Section("New records") {
                        ForEach(records, id: \.self) { Text($0) }
                    }
                }

                Section("Exercises") {
                    ForEach(workout.groups) { group in
                        VStack(alignment: .leading) {
                            Text(group.title)
                            Text(group.sets.map(\.summary).joined(separator: ", "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Workout done")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } }
            }
        }
    }

    /// Exercises where today's best estimated 1RM beats every earlier day.
    private var personalRecords: [String] {
        workout.groups.compactMap { group in
            let best = group.sets.filter(\.isDone).map(\.estimatedOneRepMax).max() ?? 0
            let before = group.exercise.bestOneRepMax(variant: group.variant, before: workout.date)
            guard best > 0, before > 0, best > before else { return nil }
            return "\(group.title): est. 1RM \(best.clean) kg (was \(before.clean))"
        }
    }
}
