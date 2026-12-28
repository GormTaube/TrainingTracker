import SwiftUI
import SwiftData

/// Figma "07 History 1": totals with a stacked muscle-group bar, a bubble chart of the last
/// 12 months by muscle group, then every workout by month.
struct HistoryView: View {
    @Environment(\.showScreen) private var showScreen
    /// The exercise library lives here for now (Gorm, 19 Dec), pushed in like the exercise detail.
    @State private var showExercises = false
    @State private var showCalendar = false
    @Query private var allExercises: [Exercise]
    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date, order: .reverse)
    private var workouts: [Workout]
    @State private var period: Period = .year

    enum Period: String, CaseIterable, Identifiable {
        case month = "Last 30 days"
        case year = "Last 12 months"
        case all = "All time"
        var id: String { rawValue }
        var short: String {
            switch self {
            case .month: "30 D"
            case .year: "12 M"
            case .all: "ALL"
            }
        }

        var start: Date? {
            switch self {
            case .month: Calendar.current.date(byAdding: .day, value: -30, to: .now)
            case .year: Calendar.current.date(byAdding: .month, value: -12, to: .now)
            case .all: nil
            }
        }
    }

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

    /// Totals and shares are costly with thousands of imported sets (every set is faulted in),
    /// so they are worked out once per change of the workout list and kept between visits.
    @MainActor private final class Cache {
        static let shared = Cache()
        var key: [AnyHashable] = []
        var workoutCount = 0, setCount = 0, reps = 0
        var volume = 0.0
        var allShares: [GroupShare] = []
        var periodShares: [Period: [GroupShare]] = [:]
        var groupNames: [PersistentIdentifier: String] = [:]
    }

    private var stats: Cache {
        let cache = Cache.shared
        let key: [AnyHashable] = [workouts.count, workouts.first?.date, workouts.first?.finishedAt, workouts.last?.date]
        if cache.key != key {
            let sets = workouts.flatMap(\.sets).filter(\.isDone)
            cache.key = key
            cache.workoutCount = workouts.count
            cache.setCount = sets.count
            cache.reps = sets.reduce(0) { $0 + $1.reps }
            cache.volume = workouts.reduce(0) { $0 + $1.volume }
            cache.allShares = Self.shares(of: sets)
            cache.periodShares = [:]
            cache.groupNames = [:]
        }
        if cache.periodShares[period] == nil {
            let since = period.start
            cache.periodShares[period] = Self.shares(of: workouts.filter { since == nil || $0.date >= since! }
                .flatMap(\.sets).filter(\.isDone))
        }
        return cache
    }

    var body: some View {
        ZStack {
            historyStack
                .pushedBack(showExercises || showCalendar)
            if showCalendar {
                let stats = self.stats
                HistoryCalendarView(workoutCount: workouts.count, setCount: stats.setCount,
                                    reps: stats.reps, volume: stats.volume,
                                    onBack: { withAnimation(CardMotion.push) { showCalendar = false } })
                    .edgeSwipeBack { withAnimation(CardMotion.push) { showCalendar = false } }
                    .pushedIn()
                    .zIndex(1)
            }
            if showExercises {
                ExercisesView(onBack: { withAnimation(CardMotion.push) { showExercises = false } })
                    .edgeSwipeBack { withAnimation(CardMotion.push) { showExercises = false } }
                    .pushedIn()
                    .zIndex(1)
            }
        }
    }

    /// "Exercises" row under the totals: opens the library (records, charts, edits).
    private var exercisesRow: some View {
        Button { withAnimation(CardMotion.push) { showExercises = true } } label: {
            InfoRow(label: "Exercises",
                    value: allExercises.count == 1 ? "1 exercise" : "\(allExercises.count) exercises",
                    detail: "Records, progress and edits")
        }
        .buttonStyle(.plain)
        .padding(.top, 32)
    }

    private var historyStack: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScreenHeader(title: "History")
                    .padding(.horizontal, Theme.margin)
                if workouts.isEmpty {
                    emptyHistory
                } else {
                    ScrollView {
                        // Lazy: only the month rows on screen are built.
                        LazyVStack(alignment: .leading, spacing: 0) {
                            totals
                            exercisesRow
                            bubbles
                            ForEach(months) { month in
                                monthSection(month)
                            }
                        }
                        .padding(.horizontal, Theme.margin)
                        .padding(.bottom, 32)
                    }
                    .scrollFade()
                }
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Workout.self) { WorkoutSummaryView(workout: $0, style: .detail) }
            .figmaOverlay("history")
        }
    }

    // MARK: Empty (sketch "07 History 8")

    /// First launch: zero totals over a dimmed bar of every muscle-group colour, the Exercises
    /// row, "Last 12 months" over a dashed circle with a hint, and Start a workout (opens Workout).
    private var emptyHistory: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Total").type(.rounded(12)).padding(.top, 23)
            Text("0 workouts").type(.mono(16)).frame(height: 16).padding(.top, 16)
            HStack(spacing: 0) {
                ForEach(["legs", "back", "chest", "shoulders", "biceps", "triceps", "underarms", "abs", "cardio"], id: \.self) {
                    Theme.color(forGroup: $0).opacity(Theme.dimmedOpacity)
                }
            }
            .frame(height: 24)
            .padding(.top, 16)
            ZStack(alignment: .topLeading) {
                Text("0 kg").type(.rounded(12))
                Text("0 sets").type(.rounded(12)).frame(maxWidth: .infinity, alignment: .center)
                Text("0 reps").type(.rounded(12)).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.top, 16)
            exercisesRow
            HStack(spacing: 0) {
                Text(Period.year.rawValue).type(.rounded(12))
                Spacer(minLength: 0)
                IconView(.adjust, size: 24).opacity(Theme.dimmedOpacity)
            }
            .frame(height: 12)
            .padding(.top, 35)
            ZStack {
                Circle().strokeBorder(Theme.ink.opacity(0.35), style: StrokeStyle(lineWidth: 0.5, dash: [2, 2]))
                Text("Your training shows up here after your first workout.")
                    .type(.rounded(16))
                    .lineSpacing(0)
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .frame(width: 200, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .padding(.top, 12)
            Spacer(minLength: 16)
            // Gorm (28 Dec): starts the workout, not just the Workout page.
            Button("Start a workout") {
                StartRequest.pending = true
                showScreen(.today)
            }
                .buttonStyle(PillButtonStyle())
                .padding(.bottom, Theme.bottomInset)
        }
        .padding(.horizontal, Theme.margin)
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: Totals

    /// "Total" (Rounded 12, y 144), "365 workouts" (Mono 16, y 172), 24 pt bar at y 204,
    /// kg / sets / reps (Rounded 12, y 244) at x 16, 139 and ending at 377.
    private var totals: some View {
        let stats = self.stats
        return VStack(alignment: .leading, spacing: 0) {
            // Total opens the totals and calendar page (sketch "07 History 6").
            Button { withAnimation(CardMotion.push) { showCalendar = true } } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Total").type(.rounded(12))
                    HStack(spacing: 0) {
                        Text("\(workouts.count) " + (workouts.count == 1 ? "workout" : "workouts")).type(.mono(16))
                        Spacer(minLength: 8)
                        IconView(.arrowRight, size: 24)
                    }
                    .frame(height: 16)
                    .padding(.top, 16)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 23)
            GroupBar(shares: stats.allShares)
                .frame(height: 24)
                .padding(.top, 16)
            ZStack(alignment: .topLeading) {
                Text("\(stats.volume.grouped) kg").type(.rounded(12))
                Text("\(stats.setCount.grouped) sets").type(.rounded(12))
                    .padding(.leading, 123)
                Text("\(stats.reps.grouped) reps").type(.rounded(12))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.top, 16)
        }
    }

    // MARK: Bubbles

    /// "Last 12 months" (Rounded 12, y 300) with the period button, bubbles in y 336–668.
    private var bubbles: some View {
        let shares = stats.periodShares[period] ?? []
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(period.rawValue).type(.rounded(12))
                Spacer(minLength: 0)
                // Gorm (28 Dec, A): the three periods side by side in Mono, picked one in ink,
                // the others dimmed; tap one to pick it (no menu).
                HStack(spacing: 16) {
                    ForEach(Period.allCases) { p in
                        Button(p.short) { period = p }
                            .buttonStyle(.plain)
                            .type(.mono(16))
                            .opacity(period == p ? 1 : 0.3)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                            .accessibilityLabel(p.rawValue)
                            .accessibilityAddTraits(period == p ? .isSelected : [])
                    }
                }
                .frame(height: 16)
                .animation(.easeOut(duration: 0.15), value: period)
            }
            .frame(height: 12)
            // 35 pt under the Exercises row (sketch "07 History 6": label at y 385).
            .padding(.top, 35)
            BubbleChart(shares: shares)
                .frame(height: 332)
                .padding(.top, 24)
                .animation(.spring(response: 0.5, dampingFraction: 0.85), value: period)
        }
    }

    // MARK: Months

    /// "October 2026 · 11 WORKOUTS" (Rounded 12), then rows 56 pt apart: date in Mono 16,
    /// muscle groups in Rounded 12 8 pt below, 24 pt arrow on the right.
    private func monthSection(_ month: Month) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(month.month.formatted(.dateTime.month(.wide).year())) · \(month.workouts.count) \(month.workouts.count == 1 ? "WORKOUT" : "WORKOUTS")")
                .type(.rounded(12))
                .padding(.top, 44)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(month.workouts) { workout in
                    NavigationLink(value: workout) {
                        WorkoutRow(workout: workout)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 24)
        }
    }

    /// Share of done sets per muscle group, in the library's group order.
    static func shares(of sets: [SetEntry]) -> [GroupShare] {
        struct Tally { var count = 0, reps = 0, volume = 0.0, order = 99, exercises = Set<String>() }
        var tallies: [String: Tally] = [:]
        for set in sets {
            let category = set.exercise?.category
            let name = category?.name ?? "Other"
            var tally = tallies[name, default: Tally(order: category?.sortOrder ?? 99)]
            tally.count += 1
            tally.reps += set.reps
            tally.volume += set.weightKg * Double(set.reps) * ((set.variant?.isPerSide ?? false) ? 2 : 1)
            if let exercise = set.exercise?.name { tally.exercises.insert(exercise) }
            tallies[name] = tally
        }
        let total = Double(max(1, sets.count))
        return tallies
            .map { GroupShare(name: $0.key, share: Double($0.value.count) / total, order: $0.value.order,
                              exercises: $0.value.exercises.count, sets: $0.value.count,
                              reps: $0.value.reps, volume: $0.value.volume) }
            .sorted { $0.order < $1.order }
    }
}

struct GroupShare: Identifiable, Equatable {
    let name: String
    let share: Double
    let order: Int
    var exercises = 0
    var sets = 0
    var reps = 0
    var volume = 0.0
    var id: String { name }
}

/// One 24 pt bar split by muscle group, in group colours, no gaps. Grows in from the left,
/// segment by segment, when it appears.
/// The History intro (bar growing, bubbles popping in) plays once per app run.
enum HistoryIntro {
    @MainActor static var played = false
}

struct GroupBar: View {
    let shares: [GroupShare]
    @State private var shown = HistoryIntro.played

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                    Theme.color(forGroup: share.name)
                        .frame(width: proxy.size.width * share.share)
                        .scaleEffect(x: shown ? 1 : 0.001, y: 1, anchor: .leading)
                        .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.5).delay(0.12 + 0.055 * Double(index)),
                                   value: shown)
                }
            }
        }
        .onAppear { shown = true }
        .accessibilityElement()
        .accessibilityLabel(shares.map { "\($0.name) \(Int(($0.share * 100).rounded())) %" }.joined(separator: ", "))
    }
}

/// Circles sized by share (area ∝ share), packed inside an invisible circle, with the share in
/// Rounded 16 inside. They pop in largest first; on a period change they glide and resize.
struct BubbleChart: View {
    let shares: [GroupShare]
    @State private var shown = HistoryIntro.played
    /// On a span change every blob squeezes to 78 %, glides to its new place and size, and regrows.
    @State private var squeezed = false
    /// Tapped blob: the others fade and its name and share show beside it, for 3 s or until
    /// a tap elsewhere (4.5 s).
    @State private var selected: String?
    @State private var selectionToken = 0

    var body: some View {
        GeometryReader { proxy in
            let circles = BubblePacker.pack(shares.map(\.share), in: proxy.size)
            let rank = shares.indices.sorted { shares[$0].share > shares[$1].share }
            ZStack(alignment: .topLeading) {
                // A tap on the empty chart clears the selection.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { select(nil) }
                ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                    if index < circles.count {
                        let c = circles[index]
                        let order = Double(rank.firstIndex(of: index) ?? index)
                        Circle()
                            .fill(Theme.color(forGroup: share.name))
                            .frame(width: c.r * 2, height: c.r * 2)
                            .overlay {
                                // Only on blobs big enough to hold it (and never a "0%").
                                let percent = Int((share.share * 100).rounded())
                                if c.r >= 20 && percent > 0 {
                                Text("\(percent)%")
                                    .type(.rounded(16))
                                    .foregroundStyle(Theme.ink(onGroup: share.name))
                                    .opacity(shown ? 1 : 0)
                                    .animation(.easeOut(duration: 0.3).delay(0.52 + 0.06 * order), value: shown)
                                    // Hidden on every blob while one is lifted: the share sits in the label.
                                    .opacity(selected == nil ? 1 : 0)
                                    .animation(.easeOut(duration: 0.2), value: selected)
                                }
                            }
                            // The others fade behind an opaque Base A veil, so nothing shows through
                            // the label; the picked one lifts: bigger, on top, with the overlay shadow.
                            .overlay {
                                Circle()
                                    .fill(Theme.background)
                                    .opacity(selected == nil || selected == share.name ? 0 : 0.9)
                                    .allowsHitTesting(false)
                            }
                            .scaleEffect(selected == share.name ? 1.14 : 1)
                            .cardShadow(selected == share.name)
                            // One spring up, the aim card's.
                            .animation(CardMotion.open, value: selected)
                            .contentShape(Circle())
                            // While a blob is lifted, any tap (another blob too) only puts it down.
                            .onTapGesture { select(selected == nil ? share.name : nil) }
                            .scaleEffect(shown ? (squeezed ? 0.78 : 1) : 0.001)
                            .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.26 + 0.06 * order), value: shown)
                            .animation(squeezed ? .easeIn(duration: 0.22).delay(0.045 * order)
                                                : .spring(response: 0.5, dampingFraction: 0.7).delay(0.045 * order),
                                       value: squeezed)
                            .position(x: c.x, y: c.y)
                            .animation(.spring(response: 0.7, dampingFraction: 0.82).delay(0.045 * order), value: c.x)
                            .animation(.spring(response: 0.7, dampingFraction: 0.82).delay(0.045 * order), value: c.r)
                            .transition(.scale(scale: 0.001).combined(with: .opacity))
                            .zIndex(selected == share.name ? 1 : 0)
                    }
                }
                if let name = selected, let index = shares.firstIndex(where: { $0.name == name }), index < circles.count {
                    let c = circles[index]
                    let share = shares[index]
                    // Figma 07 History 3/4: the block is centred on the blob, 16 pt from its lifted edge.
                    let edge = c.r * 1.14 + 16
                    let onRight = c.x + edge + 96 <= proxy.size.width
                    // Name and share (Mono 16, 4 apart), then 16 down: exercises, sets, reps, kg (Rounded 12, 4 apart).
                    let lines: [(String, FigmaType, CGFloat)] = [
                        (name, .mono(16), 0),
                        ("\(Int((share.share * 100).rounded()))%", .mono(16), 4),
                        ("\(share.exercises) exercises", .rounded(12), 16),
                        ("\(share.sets.grouped) sets", .rounded(12), 4),
                        ("\(share.reps.grouped) reps", .rounded(12), 4),
                        ("\(share.volume.grouped) kg", .rounded(12), 4),
                    ]
                    VStack(alignment: onRight ? .leading : .trailing, spacing: 0) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(line.0).type(line.1)
                                .padding(.top, line.2)
                        }
                    }
                    .fixedSize()
                    .frame(width: 200, alignment: onRight ? .leading : .trailing)
                    .position(x: onRight ? c.x + edge + 100 : c.x - edge - 100, y: c.y)

                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .offset(x: onRight ? -6 : 6)))
                    .id(name)
                }
            }
            .animation(.easeOut(duration: 0.25), value: selected)
        }
        .onAppear {
            shown = true
            HistoryIntro.played = true
        }
        .onChange(of: shares) {
            selected = nil
            squeezed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { squeezed = false }
        }
        .accessibilityElement()
        .accessibilityLabel(shares.map { "\($0.name) \(Int(($0.share * 100).rounded())) %" }.joined(separator: ", "))
    }

    private func select(_ name: String?) {
        selected = name
        selectionToken += 1
        guard name != nil else { return }
        let token = selectionToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
            if token == selectionToken { selected = nil }
        }
    }
}

/// Greedy circle packing: biggest first in the middle, each next circle touching two placed
/// ones as close to the centre as it can go, then the cluster fitted into an invisible circle
/// as wide as the chart is tall: together the bubbles make up the whole (100 %).
enum BubblePacker {
    struct Circle { var x: CGFloat; var y: CGFloat; var r: CGFloat }

    static func pack(_ values: [Double], in size: CGSize) -> [Circle] {
        guard !values.isEmpty, size.width > 0, size.height > 0 else { return [] }
        let order = values.indices.sorted { values[$0] > values[$1] }
        var placed: [Int: Circle] = [:]
        let gap: CGFloat = 0.02
        for (n, index) in order.enumerated() {
            let r = CGFloat(sqrt(max(values[index], 0.0001)))
            if n == 0 { placed[index] = Circle(x: 0, y: 0, r: r); continue }
            if n == 1 {
                let a = placed[order[0]]!
                placed[index] = Circle(x: a.r + r + gap, y: 0, r: r)
                continue
            }
            var best: Circle?
            let others = Array(placed.values)
            for i in others.indices {
                for j in others.indices where j > i {
                    for candidate in tangent(others[i], others[j], r: r + gap) {
                        let c = Circle(x: candidate.x, y: candidate.y, r: r)
                        let clear = others.allSatisfy { hypot($0.x - c.x, $0.y - c.y) >= $0.r + c.r + gap * 0.99 }
                        if clear, best == nil || hypot(c.x, c.y) < hypot(best!.x, best!.y) { best = c }
                    }
                }
            }
            placed[index] = best ?? Circle(x: 0, y: CGFloat(n) * 2, r: r)
        }
        let all = values.indices.compactMap { placed[$0] }
        // The invisible circle around them all: start at the area-weighted centre and nudge it
        // towards the farthest edge until the enclosing radius stops shrinking.
        let area = all.reduce(0) { $0 + $1.r * $1.r }
        var cx = all.reduce(0) { $0 + $1.x * $1.r * $1.r } / area
        var cy = all.reduce(0) { $0 + $1.y * $1.r * $1.r } / area
        func reach(_ c: Circle) -> CGFloat { hypot(c.x - cx, c.y - cy) + c.r }
        for _ in 0..<40 {
            guard let far = all.max(by: { reach($0) < reach($1) }) else { break }
            let d = max(hypot(far.x - cx, far.y - cy), 0.0001), step = reach(far) * 0.02
            cx += (far.x - cx) / d * step
            cy += (far.y - cy) / d * step
        }
        let radius = all.map(reach).max() ?? 1
        let scale = min(size.width, size.height) / 2 / radius
        return all.map { Circle(x: size.width / 2 + ($0.x - cx) * scale,
                                y: size.height / 2 + ($0.y - cy) * scale,
                                r: $0.r * scale) }
    }

    /// Centres of a circle of radius r touching both a and b.
    private static func tangent(_ a: Circle, _ b: Circle, r: CGFloat) -> [CGPoint] {
        let ra = a.r + r, rb = b.r + r
        let dx = b.x - a.x, dy = b.y - a.y
        let d = hypot(dx, dy)
        guard d > 0, d <= ra + rb, d >= abs(ra - rb) else { return [] }
        let along = (ra * ra - rb * rb + d * d) / (2 * d)
        let h = sqrt(max(0, ra * ra - along * along))
        let mx = a.x + along * dx / d, my = a.y + along * dy / d
        return [CGPoint(x: mx - h * dy / d, y: my + h * dx / d),
                CGPoint(x: mx + h * dy / d, y: my - h * dx / d)]
    }
}

/// "Thu 22 Oct" in Mono 16, its muscle groups in Rounded 12 8 pt below, arrow on the right.
struct WorkoutRow: View {
    let workout: Workout

    private var groupNames: String {
        var names: [String] = []
        for group in workout.groups {
            if let name = group.exercise.category?.name, !names.contains(name) { names.append(name) }
        }
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(workout.date.werksDay)
                .type(.mono(16))
            Text(groupNames)
                .type(.rounded(12))
                .padding(.top, 24)
            IconView(.arrowRight, size: 24)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, -4)
        }
        .frame(height: 56, alignment: .topLeading)
        .contentShape(Rectangle())
    }
}
