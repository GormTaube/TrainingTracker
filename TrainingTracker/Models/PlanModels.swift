import Foundation
import SwiftData

/// How often a plan trains. The Workout page uses it to tell a training day from a rest day.
enum Cadence: String, CaseIterable, Identifiable, Codable {
    case everyDay = "daily"
    case everyOtherDay = "alternate"
    case two = "2"
    case three = "3"
    case four = "4"
    case five = "5"
    case six = "6"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .everyDay: "Every day"
        case .everyOtherDay: "Every other day"
        default: "\(rawValue) days a week"
        }
    }

    /// Whether today is a rest day, given the finished workouts (any order).
    func isRestDay(workouts: [Date], now: Date = .now, calendar: Calendar = .current) -> Bool {
        if workouts.contains(where: { calendar.isDate($0, inSameDayAs: now) }) { return true }
        switch self {
        case .everyDay:
            return false
        case .everyOtherDay:
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
            return workouts.contains { calendar.isDate($0, inSameDayAs: yesterday) }
        default:
            var monday = calendar
            monday.firstWeekday = 2
            guard let week = monday.dateInterval(of: .weekOfYear, for: now) else { return false }
            let done = workouts.filter { week.contains($0) }.count
            return done >= (Int(rawValue) ?? 7)
        }
    }
}

extension Cadence {
    /// The first day from tomorrow on that is not a rest day (at most two weeks ahead).
    func nextTrainingDay(workouts: [Date], now: Date = .now, calendar: Calendar = .current) -> Date {
        var day = calendar.startOfDay(for: now)
        for _ in 0..<14 {
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            if !isRestDay(workouts: workouts, now: day.addingTimeInterval(12 * 3600), calendar: calendar) {
                return day
            }
        }
        return day
    }

    /// "tomorrow", or the weekday ("on Tuesday") for a later day this week, else "on 5 Jan".
    static func dayText(_ day: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: day)).day ?? 1
        if days <= 1 { return "tomorrow" }
        if days < 7 { return "on " + day.formatted(.dateTime.weekday(.wide).locale(.werks)) }
        return "on " + day.werksShort
    }
}

/// One day of the Plan page's week strip.
struct PlanDay: Identifiable {
    enum State { case done, planned, rest }
    let date: Date
    let state: State
    let isToday: Bool
    /// The plan workout expected that day (planned days only).
    let workout: String?
    var id: Date { date }
}

extension Plan {
    /// True before the day the plan was set to start.
    func notStarted(on day: Date, calendar: Calendar = .current) -> Bool {
        guard let startsAt else { return false }
        return calendar.startOfDay(for: day) < calendar.startOfDay(for: startsAt)
    }

    /// The workouts the cadence counts: those done since the plan was put to use. Training before
    /// that doesn't make the chosen start day a rest day (Gorm, 30 Dec).
    private func counted(_ workouts: [Date]) -> [Date] {
        let from = max(startsAt ?? createdAt, createdAt)
        return workouts.filter { $0 >= from }
    }

    /// Rest by the cadence, or the plan hasn't started yet.
    func isRestDay(workouts: [Date], now: Date = .now, calendar: Calendar = .current) -> Bool {
        rests(after: counted(workouts), now: now, calendar: calendar)
    }

    /// The same for workouts already counted, or projected ahead.
    private func rests(after workouts: [Date], now: Date, calendar: Calendar) -> Bool {
        notStarted(on: now, calendar: calendar) || cadence.isRestDay(workouts: workouts, now: now, calendar: calendar)
    }

    /// The next day with a planned workout: the start day while the plan hasn't started.
    func nextTrainingDay(workouts: [Date], now: Date = .now, calendar: Calendar = .current) -> Date {
        if notStarted(on: now, calendar: calendar), let startsAt { return startsAt }
        return cadence.nextTrainingDay(workouts: counted(workouts), now: now, calendar: calendar)
    }

    /// Monday to Sunday of this week: past days done or rest from the log; today and later
    /// projected with the cadence, the workouts following the plan's turn.
    func week(workouts: [Date], now: Date = .now, calendar base: Calendar = .current) -> [PlanDay] {
        var calendar = base
        calendar.firstWeekday = 2
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        let today = calendar.startOfDay(for: now)
        let order = orderedWorkouts
        var turn = nextIndex
        var projected = counted(workouts)
        var days: [PlanDay] = []
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: week.start) else { continue }
            let isToday = calendar.isDate(day, inSameDayAs: today)
            let trained = workouts.contains { calendar.isDate($0, inSameDayAs: day) }
            if trained {
                days.append(PlanDay(date: day, state: .done, isToday: isToday, workout: nil))
            } else if day < today {
                days.append(PlanDay(date: day, state: .rest, isToday: false, workout: nil))
            } else {
                let noon = day.addingTimeInterval(12 * 3600)
                if rests(after: projected, now: noon, calendar: calendar) || order.isEmpty {
                    days.append(PlanDay(date: day, state: .rest, isToday: isToday, workout: nil))
                } else {
                    let name = order[((turn % order.count) + order.count) % order.count].name
                    days.append(PlanDay(date: day, state: .planned, isToday: isToday, workout: name))
                    projected.append(noon)
                    turn += 1
                }
            }
        }
        return days
    }

    /// Days from today through `end` that the cadence plans a workout on, each with the plan
    /// workout due (the History calendar's sage days). Today counts only when not trained yet.
    func plannedDays(through end: Date, workouts: [Date], now: Date = .now,
                     calendar: Calendar = .current) -> [Date: PlanWorkout] {
        let order = orderedWorkouts
        guard !order.isEmpty else { return [:] }
        var day = calendar.startOfDay(for: now)
        var turn = nextIndex
        var projected = counted(workouts)
        var result: [Date: PlanWorkout] = [:]
        while day <= end {
            let trained = workouts.contains { calendar.isDate($0, inSameDayAs: day) }
            let noon = day.addingTimeInterval(12 * 3600)
            if !trained, !rests(after: projected, now: noon, calendar: calendar) {
                result[day] = order[((turn % order.count) + order.count) % order.count]
                projected.append(noon)
                turn += 1
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }
}

/// A training plan: workouts done in turn at a cadence. Made from a split template and then
/// the user's own to change. One plan is current at a time.
@Model
final class Plan {
    var name: String
    /// The template it was made from ("Push / Pull / Legs"), shown as Split.
    var split: String
    var cadenceRaw: String
    var isCurrent: Bool
    /// Kept under "My splits" on the Plan page (an edited split the user named).
    /// A plan that is neither current nor saved is a draft and is cleared away.
    var isSaved: Bool = false
    var createdAt: Date
    /// First day the plan runs (chosen when it was put to use); days before it are rest days.
    var startsAt: Date? = nil
    /// Index (by order) of the workout whose turn is next.
    var nextIndex: Int
    @Relationship(deleteRule: .cascade, inverse: \PlanWorkout.plan)
    var workouts: [PlanWorkout] = []

    init(name: String, split: String, cadence: Cadence, isCurrent: Bool = true) {
        self.name = name
        self.split = split
        self.cadenceRaw = cadence.rawValue
        self.isCurrent = isCurrent
        self.createdAt = .now
        self.nextIndex = 0
    }

    var cadence: Cadence {
        get { Cadence(rawValue: cadenceRaw) ?? .everyOtherDay }
        set { cadenceRaw = newValue.rawValue }
    }

    var orderedWorkouts: [PlanWorkout] { workouts.sorted { $0.order < $1.order } }

    /// The workout whose turn it is.
    var next: PlanWorkout? {
        let list = orderedWorkouts
        guard !list.isEmpty else { return nil }
        return list[((nextIndex % list.count) + list.count) % list.count]
    }

    /// Everything a user can change in a split, to tell an edited draft from its source.
    var signature: String {
        cadenceRaw + "|" + orderedWorkouts.map { workout in
            workout.name + ":" + workout.orderedItems.map {
                "\($0.exercise?.name ?? "")/\($0.variant?.name ?? "")/\($0.sets)x\($0.reps)-\($0.repsMax)"
            }.joined(separator: ",")
        }.joined(separator: ";")
    }

    /// A copy with its own workouts and items (same exercises), inserted in the context.
    func duplicate(in context: ModelContext, name: String? = nil,
                   isCurrent: Bool = false, isSaved: Bool = false) -> Plan {
        let copy = Plan(name: name ?? self.name, split: split, cadence: cadence, isCurrent: isCurrent)
        copy.isSaved = isSaved
        context.insert(copy)
        for workout in orderedWorkouts {
            let w = PlanWorkout(name: workout.name, order: workout.order)
            context.insert(w)
            w.plan = copy
            for item in workout.orderedItems {
                let i = PlanItem(exercise: item.exercise, variant: item.variant,
                                 order: item.order, sets: item.sets, reps: item.reps)
                i.repsMax = item.repsMax
                context.insert(i)
                i.workout = w
            }
        }
        return copy
    }

    /// Removes drafts left by split previews (plans neither current nor saved).
    static func clearDrafts(in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Plan>())) ?? []
        for plan in all where !plan.isCurrent && !plan.isSaved { context.delete(plan) }
        try? context.save()
    }

    /// Makes this plan the one current plan: the old current plan is removed (saved splits stay).
    func makeCurrent(in context: ModelContext, startsAt: Date? = nil, firstIndex: Int = 0) {
        let all = (try? context.fetch(FetchDescriptor<Plan>())) ?? []
        for plan in all where plan.isCurrent && plan.persistentModelID != persistentModelID {
            context.delete(plan)
        }
        isCurrent = true
        isSaved = false
        nextIndex = firstIndex
        createdAt = .now
        self.startsAt = startsAt.map { Calendar.current.startOfDay(for: $0) }
        try? context.save()
    }

    /// Moves the turn on past the given workout (after it was trained).
    /// Only when it was the one due: another workout picked on Home leaves the plan's next in place.
    func advance(past workoutName: String) {
        let list = orderedWorkouts
        guard next?.name == workoutName else { return }
        guard let index = list.firstIndex(where: { $0.name == workoutName }) else { return }
        nextIndex = (index + 1) % max(list.count, 1)
    }
}

/// One workout in a plan, e.g. "Push A".
@Model
final class PlanWorkout {
    var name: String
    var order: Int
    var plan: Plan?
    @Relationship(deleteRule: .cascade, inverse: \PlanItem.workout)
    var items: [PlanItem] = []

    init(name: String, order: Int) {
        self.name = name
        self.order = order
    }

    var orderedItems: [PlanItem] { items.sorted { $0.order < $1.order } }
    var setCount: Int { items.reduce(0) { $0 + $1.sets } }
}

/// An exercise in a plan workout with its base sets and reps.
@Model
final class PlanItem {
    var workout: PlanWorkout?
    var exercise: Exercise?
    var variant: Variant?
    var order: Int
    var sets: Int
    /// Reps, or the bottom of the range when `repsMax` is above it.
    var reps: Int
    /// Top of a rep range ("3 × 8–12"); 0 or not above `reps` means a fixed count.
    var repsMax: Int = 0

    init(exercise: Exercise?, variant: Variant? = nil, order: Int, sets: Int, reps: Int) {
        self.exercise = exercise
        self.variant = variant
        self.order = order
        self.sets = sets
        self.reps = reps
    }

    var hasRange: Bool { repsMax > reps }
    /// "10" or "8–12".
    var repsText: String { hasRange ? "\(reps)–\(repsMax)" : "\(reps)" }

    var title: String {
        guard let exercise else { return "Removed exercise" }
        if let variant { return "\(exercise.name) · \(variant.name)" }
        return exercise.name
    }
}
