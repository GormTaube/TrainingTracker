import SwiftUI
import SwiftData

/// Figma "07 History 1": totals with a stacked muscle-group bar, a bubble chart of the last
/// 12 months by muscle group, then every workout by month.
struct HistoryView: View {
    @Query(filter: #Predicate<Workout> { !$0.isActive }, sort: \Workout.date, order: .reverse)
    private var workouts: [Workout]
    @State private var period: Period = .year

    enum Period: String, CaseIterable, Identifiable {
        case month = "Last 30 days"
        case year = "Last 12 months"
        case all = "All time"
        var id: String { rawValue }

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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScreenHeader(title: "History")
                    .padding(.horizontal, Theme.margin)
                if workouts.isEmpty {
                    Text("No workouts yet. Press Start on Today, or import your FitNotes 2 history in Settings.")
                        .font(Theme.rounded(16))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.margin)
                        .padding(.top, 24)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            totals
                            bubbles
                            ForEach(months) { month in
                                monthSection(month)
                            }
                        }
                        .padding(.horizontal, Theme.margin)
                        .padding(.bottom, 32)
                    }
                }
            }
            .foregroundStyle(Theme.ink)
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Workout.self) { WorkoutSummaryView(workout: $0, style: .detail) }
            .figmaOverlay("history")
        }
    }

    // MARK: Totals

    /// "Total" (Rounded 12, y 144), "365 workouts" (Mono 16, y 172), 24 pt bar at y 204,
    /// kg / sets / reps (Rounded 12, y 244) at x 16, 139 and ending at 377.
    private var totals: some View {
        let sets = workouts.flatMap(\.sets).filter(\.isDone)
        let volume = workouts.reduce(0) { $0 + $1.volume }
        let reps = sets.reduce(0) { $0 + $1.reps }
        return VStack(alignment: .leading, spacing: 0) {
            Text("Total").type(.rounded(12))
                .padding(.top, 23)
            Text("\(workouts.count) workouts").type(.mono(16))
                .padding(.top, 16)
            GroupBar(shares: Self.shares(of: sets))
                .frame(height: 24)
                .padding(.top, 16)
            ZStack(alignment: .topLeading) {
                Text("\(volume.formatted(.number.precision(.fractionLength(0)))) kg").type(.rounded(12))
                Text("\(sets.count.formatted()) sets").type(.rounded(12))
                    .padding(.leading, 123)
                Text("\(reps.formatted()) reps").type(.rounded(12))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.top, 16)
        }
    }

    // MARK: Bubbles

    /// "Last 12 months" (Rounded 12, y 300) with the period button, bubbles in y 336–668.
    private var bubbles: some View {
        let since = period.start
        let sets = workouts.filter { since == nil || $0.date >= since! }.flatMap(\.sets).filter(\.isDone)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(period.rawValue).type(.rounded(12))
                Spacer(minLength: 0)
                Menu {
                    Picker("Period", selection: $period) {
                        ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    IconView(.adjust, size: 24)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .frame(width: 24, height: 24)
                .accessibilityLabel("Period")
            }
            .frame(height: 12)
            .padding(.top, 44)
            BubbleChart(shares: Self.shares(of: sets))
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
                                Text("\(Int((share.share * 100).rounded()))%")
                                    .type(.rounded(16))
                                    .foregroundStyle(Theme.ink)
                                    .opacity(shown ? 1 : 0)
                                    .animation(.easeOut(duration: 0.3).delay(0.52 + 0.06 * order), value: shown)
                                    // The share moves out beside the blob while it's focused.
                                    .opacity(selected == share.name ? 0 : 1)
                                    .animation(.easeOut(duration: 0.2), value: selected)
                            }
                            // The others fade behind an opaque Base A veil, so nothing shows through
                            // the label; the picked one lifts: bigger, on top, with the overlay shadow.
                            .overlay {
                                Circle()
                                    .fill(Theme.background)
                                    .opacity(selected == nil || selected == share.name ? 0 : 0.88)
                                    .allowsHitTesting(false)
                            }
                            .scaleEffect(selected == share.name ? 1.14 : 1)
                            .cardShadow(selected == share.name)
                            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: selected)
                            // Tap feedback: a liquid wobble, squash wide then stretch tall, then settle.
                            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1),
                                              trigger: selected == share.name ? selectionToken : -1) { view, scale in
                                view.scaleEffect(x: scale.width, y: scale.height)
                            } keyframes: { _ in
                                KeyframeTrack(\.width) {
                                    CubicKeyframe(1.08, duration: 0.1)
                                    CubicKeyframe(0.91, duration: 0.11)
                                    CubicKeyframe(1.04, duration: 0.11)
                                    CubicKeyframe(0.98, duration: 0.12)
                                    CubicKeyframe(1, duration: 0.16)
                                }
                                KeyframeTrack(\.height) {
                                    CubicKeyframe(0.85, duration: 0.1)
                                    CubicKeyframe(1.06, duration: 0.11)
                                    CubicKeyframe(0.95, duration: 0.11)
                                    CubicKeyframe(1.03, duration: 0.12)
                                    CubicKeyframe(1, duration: 0.16)
                                }
                            }
                            .contentShape(Circle())
                            .onTapGesture { select(selected == share.name ? nil : share.name) }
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
                    let onRight = c.x + c.r + 12 + 116 <= proxy.size.width
                    // Name and share, then what's behind it: exercises, sets, reps, kg.
                    let lines: [(String, FigmaType, CGFloat)] = [
                        (name.uppercased(), .mono(16), 0),
                        ("\(Int((share.share * 100).rounded()))%", .rounded(16), 8),
                        ("\(share.exercises) exercises", .rounded(12), 14),
                        ("\(share.sets.formatted()) sets", .rounded(12), 6),
                        ("\(share.reps.formatted()) reps", .rounded(12), 6),
                        ("\(share.volume.formatted(.number.precision(.fractionLength(0)))) kg", .rounded(12), 6),
                    ]
                    VStack(alignment: onRight ? .leading : .trailing, spacing: 0) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(line.0).type(line.1)
                                .padding(.top, line.2)
                        }
                    }
                    .fixedSize()
                    .frame(width: 200, alignment: onRight ? .leading : .trailing)
                    .position(x: onRight ? c.x + c.r + 12 + 100 : c.x - c.r - 12 - 100,
                              y: min(max(c.y, 56), proxy.size.height - 56))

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
            Text(workout.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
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
