import SwiftUI
import SwiftData

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date, order: .reverse)
    private var workouts: [Workout]

    struct Month: Identifiable {
        let month: Date
        let workouts: [Workout]
        var id: Date { month }
    }

    /// Workouts grouped by month, newest first.
    private var months: [Month] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: workouts) {
            calendar.date(from: calendar.dateComponents([.year, .month], from: $0.date)) ?? $0.date
        }
        return grouped.map { Month(month: $0.key, workouts: $0.value) }.sorted { $0.month > $1.month }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(months) { month in
                    Section("\(month.month.formatted(.dateTime.month(.wide).year())) · \(month.workouts.count) workouts") {
                        ForEach(month.workouts) { workout in
                            NavigationLink(value: workout) { WorkoutRow(workout: workout) }
                                .swipeActions {
                                    Button("Delete", role: .destructive) {
                                        context.delete(workout)
                                        try? context.save()
                                    }
                                }
                        }
                    }
                }
            }
            .navigationTitle("History")
            .menuToolbar()
            .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
            .overlay {
                if workouts.isEmpty {
                    ContentUnavailableView("No workouts yet",
                                           systemImage: "calendar",
                                           description: Text("Press START on the Today tab."))
                }
            }
        }
    }
}

struct WorkoutRow: View {
    let workout: Workout

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(workout.date.formatted(.dateTime.weekday(.abbreviated).day().month()))
                    .font(.headline)
                Spacer()
                if let duration = workout.duration {
                    Text(Duration.seconds(duration).formatted(.time(pattern: .hourMinute)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            Text(workout.groups.map(\.exercise.name).joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
}

struct WorkoutDetailView: View {
    @Bindable var workout: Workout

    var body: some View {
        List {
            Section {
                if let start = workout.startedAt {
                    LabeledContent("Started", value: start.formatted(date: .omitted, time: .shortened))
                }
                if let end = workout.finishedAt {
                    LabeledContent("Finished", value: end.formatted(date: .omitted, time: .shortened))
                }
                if let duration = workout.duration {
                    LabeledContent("Duration", value: Duration.seconds(duration).formatted(.time(pattern: .hourMinute)))
                }
                LabeledContent("Sets", value: "\(workout.sets.count)")
                LabeledContent("Volume", value: "\(workout.volume.clean) kg")
                if workout.isImported {
                    Text("Imported from FitNotes 2").foregroundStyle(.secondary)
                }
            }

            ForEach(workout.groups) { group in
                Section(group.title) {
                    ForEach(Array(group.sets.enumerated()), id: \.element.persistentModelID) { index, set in
                        HStack {
                            Text("\(index + 1)").foregroundStyle(.secondary).frame(width: 20)
                            Text(set.summary)
                            if !set.notes.isEmpty {
                                Spacer()
                                Text(set.notes).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section("Notes") {
                TextField("Notes", text: $workout.notes, axis: .vertical)
            }
        }
        .navigationTitle(workout.date.formatted(date: .abbreviated, time: .omitted))
    }
}
