import SwiftUI
import SwiftData

// MARK: - History total and calendar (sketches "07 History 6 - Calendar", "07 History 7", 20 Dec)

/// Opened from the Total row on History. Totals as a list, then the picked day's workouts
/// (today to begin with) and a month calendar: one 44 pt dot per day, coloured as the Plan
/// page's week strip (Gorm, 21 Dec): charcoal = trained, sage = planned (once the plan has
/// started), sage outline = nothing, a 1 pt Accent ring on today. Picking another day fades the
/// rest to 35 %.
struct HistoryCalendarView: View {
    let workoutCount: Int
    let setCount: Int
    let reps: Int
    let volume: Double
    var onBack: () -> Void

    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date)
    private var workouts: [Workout]

    @Query(filter: #Predicate<Plan> { $0.isCurrent }) private var current: [Plan]

    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    /// 1 = going to the next month (the dots leave to the left), -1 = the previous one.
    @State private var direction: CGFloat = 1

    private var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2 // Weeks start on Monday, as in the sketches.
        return c
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScreenHeader(leading: {
                    IconButton(.arrowLeft, label: "Back", action: onBack)
                }, trailing: { EmptyView() })
                .padding(.horizontal, Theme.margin)

                // Margins inside the scroll view, so sliding months run to the screen edges.
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        totals
                        dayWorkouts
                        monthBar
                        grid
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 40)
                }
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Workout.self) { WorkoutSummaryView(workout: $0, style: .detail) }
        }
    }

    // MARK: Totals

    /// "Total" (Rounded 12, y 142), workouts (Mono 16, y 170), then sets, reps and kg in
    /// Rounded 12, 20 pt apart from y 194.
    private var totals: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Total").type(.rounded(12))
            Text("\(workoutCount.formatted(.number.locale(.werks))) workouts")
                .type(.mono(16))
                .padding(.top, 16)
            VStack(alignment: .leading, spacing: 8) {
                Text("\(setCount.formatted(.number.locale(.werks))) sets").type(.rounded(12))
                Text("\(reps.formatted(.number.locale(.werks))) reps").type(.rounded(12))
                Text("\(volume.formatted(.number.locale(.werks).precision(.fractionLength(0)))) kg").type(.rounded(12))
            }
            .padding(.top, 8)
        }
        .padding(.top, 21.5)
    }

    // MARK: Picked day

    private var picked: [Workout] {
        workouts.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    /// Planned days from today to the end of the shown (or picked) month, once the plan has
    /// started (its first workout logged).
    private var planned: [Date: PlanWorkout] {
        guard let plan = current.first,
              workouts.contains(where: { $0.planWorkoutName != nil && $0.date >= plan.createdAt }) else { return [:] }
        let last = max(month, day)
        guard let end = calendar.dateInterval(of: .month, for: last)?.end else { return [:] }
        return plan.plannedDays(through: end, workouts: workouts.map(\.date), calendar: calendar)
    }

    /// "Today" or "Thu 22 Oct" (Rounded 12), then each workout: name in Mono 32 with a 40 pt
    /// arrow, duration, exercises and sets in Rounded 12 20 pt apart, the note beside the
    /// duration at x 139. Workouts are 32 pt apart.
    private var dayWorkouts: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(calendar.isDateInToday(day) ? "Today" : day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                .type(.rounded(12))
            if picked.isEmpty, let due = planned[day] {
                plannedEntry(due)
                    .padding(.top, 16)
            } else if picked.isEmpty {
                // Same style as a workout's name (Gorm, 20 Dec).
                Text("Rest day")
                    .type(.mono(32))
                    .padding(.top, 16)
                    .frame(height: 92, alignment: .topLeading)
            } else {
                VStack(alignment: .leading, spacing: 32) {
                    ForEach(picked) { workout in
                        NavigationLink(value: workout) {
                            entry(workout)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 16)
            }
        }
        .padding(.top, 32)
    }

    /// A planned day: the plan workout's name (Mono 32), "Planned", exercises and sets.
    private func plannedEntry(_ workout: PlanWorkout) -> some View {
        let items = workout.orderedItems
        let sets = items.reduce(0) { $0 + $1.sets }
        return VStack(alignment: .leading, spacing: 8) {
            Text(workout.name)
                .type(.mono(32))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 32)
            Text("Planned").type(.rounded(12))
            Text("\(items.count) \(items.count == 1 ? "exercise" : "exercises")").type(.rounded(12))
            Text("\(sets) \(sets == 1 ? "set" : "sets")").type(.rounded(12))
        }
        .frame(height: 92, alignment: .topLeading)
    }

    private func entry(_ workout: Workout) -> some View {
        let sets = workout.sets.filter(\.isDone).count
        let exercises = workout.groups.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(Self.name(of: workout))
                    .type(.mono(32))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 8)
                IconView(.arrowRight)
            }
            .frame(height: 32)
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    if let d = workout.duration {
                        Text(Self.duration(d)).type(.rounded(12))
                    }
                    Text("\(exercises) \(exercises == 1 ? "exercise" : "exercises")").type(.rounded(12))
                    Text("\(sets) \(sets == 1 ? "set" : "sets")").type(.rounded(12))
                }
                if !workout.notes.isEmpty {
                    Text(workout.notes)
                        .type(.rounded(12))
                        .lineLimit(3)
                        .padding(.leading, 123)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// Until plans name workouts: the day's muscle groups, at most two ("Legs & Back").
    static func name(of workout: Workout) -> String {
        if let planned = workout.planWorkoutName { return planned }
        var names: [String] = []
        for group in workout.groups {
            if let name = group.exercise.category?.name, !names.contains(name) { names.append(name) }
        }
        return names.prefix(2).joined(separator: " & ").nilIfEmpty ?? "Workout"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 ? "\(minutes / 60)h \(String(format: "%02d", minutes % 60))min" : "\(minutes)min"
    }

    // MARK: Month

    /// Chevrons (24 pt) at the edges, month name (Rounded 12) centred, 49 pt under the day.
    private var monthBar: some View {
        HStack(spacing: 0) {
            IconButton(.chevronLeft, size: 24, label: "Previous month") { step(-1) }
            Spacer(minLength: 0)
            // The name slides the same way as the dots, 60 pt, and fades.
            ZStack {
                Text(month.formatted(.dateTime.month(.wide)) + (calendar.isDate(month, equalTo: .now, toGranularity: .year) ? "" : " \(calendar.component(.year, from: month))"))
                    .type(.rounded(12))
                    .id(month)
                    .transition(.asymmetric(
                        insertion: .offset(x: 60 * direction).combined(with: .opacity),
                        removal: .offset(x: -60 * direction).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            IconButton(.chevronRight, size: 24, label: "Next month") { step(1) }
        }
        .padding(.top, 49)
    }

    /// Sets the direction first, then changes the month on the next run loop, so the leaving
    /// month already slides the right way.
    private func step(_ by: Int) {
        guard let next = calendar.date(byAdding: .month, value: by, to: month) else { return }
        direction = by > 0 ? 1 : -1
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { month = next }
        }
    }

    /// 7 columns of 44 pt dots, 9 pt between rows, 9 pt under the month bar.
    private var grid: some View {
        let days = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let trained = Set(workouts.map { calendar.startOfDay(for: $0.date) })
        let cells: [Date?] = Array(repeating: nil, count: lead)
            + (0..<days).map { calendar.date(byAdding: .day, value: $0, to: month) }
        // 7 columns spread over the full 361 pt width: 8.83 pt between dots.
        let gap = (361 - 7 * 44) / 6.0
        let columns = (0..<7).map { GridItem(.fixed(44), spacing: $0 < 6 ? gap : 0) }
        // The month's dots slide in from the side as the old ones slide out (a full screen width);
        // swiping the dots sideways changes month too.
        return ZStack(alignment: .topLeading) {
            monthGrid(cells: cells, trained: trained, planned: planned, columns: columns)
                .id(month)
                .transition(.asymmetric(
                    insertion: .offset(x: 393 * direction),
                    removal: .offset(x: -393 * direction)))
        }
        .padding(.top, 9)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    let dx = value.translation.width, dy = value.translation.height
                    guard abs(dx) > 40, abs(dx) > abs(dy) * 1.5 else { return }
                    step(dx < 0 ? 1 : -1)
                }
        )
    }

    private func monthGrid(cells: [Date?], trained: Set<Date>, planned: [Date: PlanWorkout],
                           columns: [GridItem]) -> some View {
        let today = calendar.startOfDay(for: .now)
        let pickedToday = calendar.isDate(day, inSameDayAs: today)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 9) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                if let date {
                    let isPicked = calendar.isDate(date, inSameDayAs: day)
                    Button {
                        withAnimation(CardMotion.open) { day = calendar.startOfDay(for: date) }
                    } label: {
                        ZStack {
                            if trained.contains(date) {
                                Circle().fill(Theme.ink)
                            } else if planned[date] != nil {
                                Circle().fill(Theme.sage)
                            } else {
                                Circle().strokeBorder(Theme.sage, lineWidth: 1)
                            }
                            if date == today {
                                Circle().strokeBorder(Theme.accent, lineWidth: 1).padding(-1)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .opacity(pickedToday || isPicked ? 1 : 0.35)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
