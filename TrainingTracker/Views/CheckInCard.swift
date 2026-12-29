import SwiftUI
import SwiftData

// MARK: - Weekly check-in

/// What last week (Monday to Sunday) added up to, and how it compares with the week before.
struct WeekReport {
    let start: Date
    let workouts: Int
    /// Workouts the plan's cadence asked for (nil without a plan or with "every day").
    let planned: Int?
    let sets: Int
    let volume: Double
    /// Volume change against the week before, in percent (nil when that week was empty).
    let change: Int?
    /// The heaviest set by estimated 1RM: exercise name and kg.
    let best: (name: String, kg: Double)?

    static func lastWeek(workouts: [Workout], plan: Plan?, now: Date = .now) -> WeekReport? {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        guard let thisWeek = calendar.dateInterval(of: .weekOfYear, for: now),
              let lastStart = calendar.date(byAdding: .day, value: -7, to: thisWeek.start),
              let prevStart = calendar.date(byAdding: .day, value: -14, to: thisWeek.start) else { return nil }
        let last = workouts.filter { $0.date >= lastStart && $0.date < thisWeek.start }
        let prev = workouts.filter { $0.date >= prevStart && $0.date < lastStart }
        guard !last.isEmpty || plan != nil else { return nil }
        let volume = last.reduce(0) { $0 + $1.volume }
        let prevVolume = prev.reduce(0) { $0 + $1.volume }
        let done = last.flatMap { $0.sets.filter { $0.isDone && !$0.isWarmup } }
        let top = done.max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
        var planned: Int?
        if let plan {
            switch plan.cadence {
            case .everyDay: planned = 7
            case .everyOtherDay: planned = 4
            default: planned = Int(plan.cadence.rawValue)
            }
        }
        return WeekReport(start: lastStart, workouts: last.count, planned: planned, sets: done.count,
                          volume: volume,
                          change: prevVolume > 0 ? Int(((volume - prevVolume) / prevVolume * 100).rounded()) : nil,
                          best: top.flatMap { set in set.exercise.map { ($0.name, set.estimatedOneRepMax) } })
    }
}

enum CheckIn {
    private static let key = "checkin.week"

    /// True once per new week, until the card is closed.
    /// Off until the weekly check-in is designed (Gorm parked it, 20 Dec).
    static let enabled = false

    static func isDue(now: Date = .now) -> Bool {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return false }
        let seen = UserDefaults.standard.double(forKey: key)
        return seen < week.start.timeIntervalSince1970
    }

    static func markSeen(now: Date = .now) {
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: key)
    }
}

/// Sage card on the Workout page on the first visit of a new week: LAST WEEK, workouts against
/// the plan, sets, volume against the week before, the best lift, and "Got it".
struct CheckInCard: View {
    let report: WeekReport
    var onClose: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack(alignment: .top) {
            Theme.background.opacity(shown ? 0.7 : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("LAST WEEK").type(.mono(16))
                    Spacer(minLength: 8)
                    IconButton(.close, label: "Close") { close() }
                        .padding(.trailing, -12)
                }
                .frame(height: 16)
                .buildIn(0, shown: shown)

                VStack(alignment: .leading, spacing: 20) {
                    row("Workouts", report.planned.map { "\(report.workouts) of \($0)" } ?? "\(report.workouts)")
                    row("Sets", "\(report.sets)")
                    row("Volume", report.volume.grouped + "kg",
                        detail: report.change.map { $0 >= 0 ? "+\($0) % on the week before" : "\($0) % on the week before" })
                    if let best = report.best {
                        row("Best lift", best.name,
                            detail: "Estimated 1RM " + best.kg.formatted(.number.locale(.werks).precision(.fractionLength(1))) + "kg")
                    }
                }
                .padding(.top, 32)
                .buildIn(1, shown: shown)

                Button("Got it") { close() }
                    .buttonStyle(CardPillStyle())
                    .padding(.top, 32)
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
        .onAppear { withAnimation(CardMotion.open) { shown = true } }
    }

    private func row(_ label: String, _ value: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).type(.rounded(12))
            Text(value).type(.mono(16))
            if let detail { Text(detail).type(.rounded(12)) }
        }
    }

    private func close() {
        CheckIn.markSeen()
        withAnimation(CardMotion.close) { shown = false } completion: { onClose() }
    }
}
