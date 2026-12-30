import SwiftUI
import SwiftData

// MARK: - History total and calendar (sketches "07 History 6 - Calendar", "07 History 7", 20 Dec)

/// Opened from the Total row on History. Totals as a list, then the picked day's workouts
/// (today to begin with) and a month calendar: one 44 pt dot per day, coloured as the Plan
/// page's week strip (Gorm, 21 Dec): charcoal = trained, sage = planned (once the plan has
/// started), sage outline = nothing; DateMark for today and the picked day.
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
    /// The page the months are scrolled to. `month` follows it once the page is past halfway.
    @State private var page: Date? = Calendar.current.dateInterval(of: .month, for: .now)?.start
    /// 1 = going to the next month (its name comes in from the right), -1 = the previous one.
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
                        // The calendar slides over the day's workouts as they change (Gorm, 21 Dec:
                        // no text showing through it), so it's opaque and drawn on top.
                        VStack(alignment: .leading, spacing: 0) {
                            monthBar
                            grid
                        }
                        .background(Theme.background.padding(.horizontal, -Theme.margin))
                        .zIndex(1)
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.bottom, 40)
                }
                .scrollFade()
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
            Text("\(workoutCount.grouped) workouts")
                .type(.mono(16))
                .padding(.top, 16)
            VStack(alignment: .leading, spacing: 8) {
                Text("\(setCount.grouped) sets").type(.rounded(12))
                Text("\(reps.grouped) reps").type(.rounded(12))
                Text("\(volume.grouped) kg").type(.rounded(12))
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
        // One month further than the one shown: it can be half in view under the finger.
        let next = calendar.date(byAdding: .month, value: 1, to: month) ?? month
        let last = max(next, day)
        guard let end = calendar.dateInterval(of: .month, for: last)?.end else { return [:] }
        return plan.plannedDays(through: end, workouts: workouts.map(\.date), calendar: calendar)
    }

    /// "Today" or "Thu 22 Oct" (Rounded 12), then each workout: name in Mono 32 with a 40 pt
    /// arrow, duration, exercises and sets in Rounded 12 20 pt apart, the note beside the
    /// duration at x 139. Workouts are 32 pt apart.
    private var dayWorkouts: some View {
        // A new day replaces the old one outright (no cross-fade of two names on top of each
        // other) and fades in while the calendar slides to its new place.
        VStack(alignment: .leading, spacing: 0) {
            Text(calendar.isDateInToday(day) ? "Today" : day.werksDay)
                .type(.rounded(12))
            if picked.isEmpty, let due = planned[day] {
                plannedEntry(due)
                    .padding(.top, 16)
            } else if picked.isEmpty {
                // Same style as a workout's name (Gorm, 20 Dec).
                Text("Rest day")
                    .type(.mono(32))
                    .frame(height: 32)
                    .frame(height: Self.entryHeight, alignment: .topLeading)
                    .padding(.top, 16)
            } else {
                VStack(alignment: .leading, spacing: 32) {
                    ForEach(picked) { workout in
                        NavigationLink(value: workout) {
                            entry(workout)
                        }
                        .buttonStyle(.plain)
                    }
                }
                // One workout or a rest day: the calendar stays put (Gorm, 21 Dec).
                .frame(minHeight: Self.entryHeight, alignment: .topLeading)
                .padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(day)
        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.25).delay(0.1)),
                                removal: .identity))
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
                .frame(height: 32)
            Text("Planned").type(.rounded(12))
            Text("\(items.count) \(items.count == 1 ? "exercise" : "exercises")").type(.rounded(12))
            Text("\(sets) \(sets == 1 ? "set" : "sets")").type(.rounded(12))
        }
        .frame(height: Self.entryHeight, alignment: .topLeading)
    }

    /// A workout's block: name (32) + 8 + up to three Rounded 12 lines 8 apart (52).
    static let entryHeight: CGFloat = 92

    private func entry(_ workout: Workout) -> some View {
        let sets = workout.sets.filter(\.isDone).count
        let exercises = workout.groups.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                // Full size like "Rest day"; a long name is cut, not shrunk (Gorm, 21 Dec).
                Text(Self.name(of: workout))
                    .type(.mono(32))
                    .lineLimit(1)
                    .layoutPriority(1)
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

    /// Chevrons (24 pt) at the edges, month name (Mono 16, Gorm 21 Dec) centred, 49 pt under the day.
    private var monthBar: some View {
        HStack(spacing: 0) {
            IconButton(.chevronLeft, size: 24, label: "Previous month") { step(-1) }
            Spacer(minLength: 0)
            // The name slides the same way as the dots, 60 pt, and fades.
            ZStack {
                Text(month.formatted(.dateTime.month(.wide)) + (calendar.isDate(month, equalTo: .now, toGranularity: .year) ? "" : " \(calendar.component(.year, from: month))"))
                    .type(.mono(16))
                    .id(month)
                    .transition(.asymmetric(
                        insertion: .offset(x: 60 * direction).combined(with: .opacity),
                        removal: .offset(x: -60 * direction).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            IconButton(.chevronRight, size: 24, label: "Next month") { step(1) }
        }
        .overlay(alignment: todaySide == .some(.trailing) ? .trailing : .leading) {
            if let side = todaySide {
                Button("Today", action: goToday)
                    .type(.mono(16))
                    .buttonStyle(.plain)
                    .padding(.horizontal, 32) // 48 pt from the screen edge
                    .transition(.opacity.combined(with: .offset(x: side == .trailing ? 12 : -12)))
                    .id(side == .trailing)
            }
        }
        .animation(CardMotion.open, value: todaySide)
        .padding(.top, 49)
    }

    /// "Today" (Gorm, 21 Dec) shows only when today's month isn't on screen: on the right while
    /// looking at the past (towards today), on the left for the future.
    private var todaySide: HorizontalEdge? {
        let today = calendar.startOfDay(for: .now)
        guard let thisMonth = calendar.dateInterval(of: .month, for: today)?.start else { return nil }
        if month == thisMonth { return nil }
        return month < thisMonth ? .trailing : .leading
    }

    /// Back to this month (sliding the right way) with today picked.
    private func goToday() {
        let today = calendar.startOfDay(for: .now)
        guard let thisMonth = calendar.dateInterval(of: .month, for: today)?.start else { return }
        withAnimation(Self.slide) {
            page = thisMonth
            day = today
        }
    }

    private static let slide = Animation.spring(response: 0.42, dampingFraction: 0.9)

    private func step(_ by: Int) {
        guard let next = calendar.date(byAdding: .month, value: by, to: page ?? month),
              months.contains(next) else { return }
        withAnimation(Self.slide) { page = next }
    }

    /// The month that fills most of the page is the one named above it. The direction is set
    /// first and the month on the next run loop, so the leaving name already slides the right way.
    private func follow(_ shown: Date?) {
        guard let shown, shown != month else { return }
        direction = shown > month ? 1 : -1
        DispatchQueue.main.async {
            withAnimation(Self.slide) { month = shown }
        }
    }

    /// Every month there is to scroll to: from the first workout, at least a year back, to a year ahead.
    private var months: [Date] {
        guard let now = calendar.dateInterval(of: .month, for: .now)?.start,
              let yearBack = calendar.date(byAdding: .month, value: -12, to: now) else { return [month] }
        var first = yearBack
        if let oldest = workouts.first?.date,
           let start = calendar.dateInterval(of: .month, for: oldest)?.start, start < first {
            first = start
        }
        let back = calendar.dateComponents([.month], from: first, to: now).month ?? 12
        return (0...(back + 12)).compactMap { calendar.date(byAdding: .month, value: $0, to: first) }
    }

    /// Weekday letters, then the months side by side: they scroll with the finger and settle on
    /// one (Gorm, 30 Dec; a swipe used to set off the change).
    private var grid: some View {
        let trained = Set(workouts.map { calendar.startOfDay(for: $0.date) })
        let due = planned
        // Gorm 21 Dec: weekday letters (Rounded 12) 15 pt under the bar, the dots 9 pt under them.
        return VStack(spacing: 9) {
            HStack(spacing: DateMark.gutter) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, letter in
                    Text(letter).type(.rounded(12)).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 0) {
                    ForEach(months, id: \.self) { shown in
                        monthGrid(cells: cells(of: shown), trained: trained, planned: due)
                            .padding(.horizontal, Theme.margin)
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page, anchor: .center)
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Theme.margin) // a page is the whole screen wide
            .onChange(of: page) { _, shown in follow(shown) }
        }
        .padding(.top, 15)
    }

    /// Always six rows, so every page is as tall and nothing jumps between months.
    private func cells(of month: Date) -> [Date?] {
        let days = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead)
        for offset in 0..<days {
            cells.append(calendar.date(byAdding: .day, value: offset, to: month))
        }
        while cells.count < 42 { cells.append(nil) }
        return cells
    }

    /// Plain rows, not a lazy grid: lazy cells faded in and out while the calendar moved.
    private func monthGrid(cells: [Date?], trained: Set<Date>, planned: [Date: PlanWorkout]) -> some View {
        let rows: [[Date?]] = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
        return VStack(spacing: DateMark.gutter) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: DateMark.gutter) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, date in
                        cell(date, trained: trained, planned: planned)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ date: Date?, trained: Set<Date>, planned: [Date: PlanWorkout]) -> some View {
        let today = calendar.startOfDay(for: .now)
        if let date {
            let isPicked = calendar.isDate(date, inSameDayAs: day)
            Button {
                withAnimation(CardMotion.open) { day = calendar.startOfDay(for: date) }
            } label: {
                DateMark(status: trained.contains(date) ? .logged : planned[date] != nil ? .planned : .none,
                         isToday: date == today, isSelected: isPicked)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        } else {
            Color.clear.aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
