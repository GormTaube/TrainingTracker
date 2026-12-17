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

            // Figma: first big number's cap at y 317, the second's at y 529.
            Color.clear.frame(height: workouts.isEmpty ? 140 : 180)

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

                Color.clear.frame(height: 101)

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
        .padding(.horizontal, Theme.margin)
        .padding(.bottom, Theme.bottomInset)
        .ignoresSafeArea(edges: .bottom)
        .background(Theme.background.ignoresSafeArea())
    }
}

/// Big number with an arrow, and a row of small labels under it.
struct BigStat: View {
    let value: String
    /// Three labels: left, middle (starts at x 140) and right.
    let labels: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(value)
                    .font(Theme.rounded(66, weight: .light))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                Image(systemName: "arrow.right")
                    .font(.system(size: 30, weight: .ultraLight))
                    .padding(.trailing, 7)
            }
            HStack(spacing: 0) {
                Text(labels.first ?? "")
                    .frame(width: 124, alignment: .leading)
                if labels.count > 1 { Text(labels[1]) }
                Spacer()
                if labels.count > 2 { Text(labels[2]) }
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
