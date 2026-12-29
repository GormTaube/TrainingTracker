import Foundation

/// Suggests today's weight and reps from last session's working sets.
/// Plain Foundation so it can be checked on its own (see Tools/ImportCheck).
///
/// Rule (double progression):
/// - Every set at last session's top weight reached the reps of the first of those sets
///   → add one weight step, same reps.
/// - Otherwise → same weight, get those reps on every set first.
/// - Reps-only exercises → one more rep than the best set.
struct Suggestion: Equatable {
    let weightKg: Double
    let reps: Int
    let reason: String
    let isIncrease: Bool
}

enum Progression {
    static func suggest(last: [(weightKg: Double, reps: Int)], step: Double, usesWeight: Bool) -> Suggestion? {
        let sets = last.filter { $0.reps > 0 }
        guard !sets.isEmpty else { return nil }

        guard usesWeight, let top = sets.map(\.weightKg).max(), top > 0 else {
            let best = sets.map(\.reps).max() ?? 0
            return Suggestion(weightKg: 0, reps: best + 1,
                              reason: "Best set last time was \(best) reps. Try one more.",
                              isIncrease: true)
        }

        let atTop = sets.filter { $0.weightKg == top }
        let target = atTop.first?.reps ?? 0
        if atTop.allSatisfy({ $0.reps >= target }) {
            return Suggestion(weightKg: top + step, reps: target,
                              reason: "All \(atTop.count) sets hit \(target) reps at \(format(top)) kg last time. Add \(format(step)) kg.",
                              isIncrease: true)
        }
        let missed = atTop.filter { $0.reps < target }.count
        return Suggestion(weightKg: top, reps: target,
                          reason: "\(missed) of \(atTop.count) sets missed \(target) reps at \(format(top)) kg. Stay and get them all.",
                          isIncrease: false)
    }

    /// Planned sets for a plan item (double progression with a rep range):
    /// - every set at last session's top weight reached the top of the range → add one step,
    ///   back to the bottom of the range;
    /// - otherwise → same weight, one rep more than the weakest of those sets (within the range).
    /// A fixed rep count is a range with the same top and bottom.
    static func planned(last: [(weightKg: Double, reps: Int)], minReps: Int, maxReps: Int,
                        step: Double) -> (weightKg: Double, reps: Int, increased: Bool)? {
        let sets = last.filter { $0.reps > 0 && $0.weightKg > 0 }
        guard let top = sets.map(\.weightKg).max() else { return nil }
        let atTop = sets.filter { $0.weightKg == top }
        let high = max(minReps, maxReps)
        if atTop.allSatisfy({ $0.reps >= high }) {
            return (top + step, minReps, true)
        }
        let weakest = atTop.map(\.reps).min() ?? minReps
        return (top, min(high, max(minReps, weakest + 1)), false)
    }

    static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%g", value)
    }
}
