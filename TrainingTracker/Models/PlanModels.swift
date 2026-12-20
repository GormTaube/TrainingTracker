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

/// A training plan: workouts done in turn at a cadence. Made from a split template and then
/// the user's own to change. One plan is current at a time.
@Model
final class Plan {
    var name: String
    /// The template it was made from ("Push / Pull / Legs"), shown as Split.
    var split: String
    var cadenceRaw: String
    var isCurrent: Bool
    var createdAt: Date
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

    /// Moves the turn on past the given workout (after it was trained).
    func advance(past workoutName: String) {
        let list = orderedWorkouts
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
    var reps: Int

    init(exercise: Exercise?, variant: Variant? = nil, order: Int, sets: Int, reps: Int) {
        self.exercise = exercise
        self.variant = variant
        self.order = order
        self.sets = sets
        self.reps = reps
    }

    var title: String {
        guard let exercise else { return "Removed exercise" }
        if let variant { return "\(exercise.name) · \(variant.name)" }
        return exercise.name
    }
}
