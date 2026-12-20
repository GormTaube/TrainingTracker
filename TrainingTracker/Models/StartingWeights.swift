import Foundation
import SwiftData

/// Weights for planned sets: the last logged weight for the exercise when there is one,
/// otherwise worked out from the maxes given in the setup wizard (bench, squat, deadlift).
enum StartingWeights {
    static let benchKey = "max.bench"
    static let squatKey = "max.squat"
    static let deadliftKey = "max.deadlift"

    static var bench: Double { UserDefaults.standard.double(forKey: benchKey) }
    static var squat: Double { UserDefaults.standard.double(forKey: squatKey) }
    static var deadlift: Double { UserDefaults.standard.double(forKey: deadliftKey) }

    static func save(bench: Double, squat: Double, deadlift: Double) {
        let d = UserDefaults.standard
        d.set(bench, forKey: benchKey)
        d.set(squat, forKey: squatKey)
        d.set(deadlift, forKey: deadliftKey)
    }

    /// True when nothing has been logged yet, so the wizard should ask for maxes.
    static func needsWizard(in context: ModelContext) -> Bool {
        var descriptor = FetchDescriptor<SetEntry>(predicate: #Predicate { $0.isDone })
        descriptor.fetchLimit = 1
        return ((try? context.fetchCount(descriptor)) ?? 0) == 0
    }

    /// Weight for one planned set of `reps`.
    static func weight(for exercise: Exercise, variant: Variant?, reps: Int) -> Double {
        let last = exercise.sets
            .filter { $0.isDone && !$0.isWarmup && $0.variant?.persistentModelID == variant?.persistentModelID }
            .max { ($0.completedAt ?? $0.workout?.date ?? .distantPast) < ($1.completedAt ?? $1.workout?.date ?? .distantPast) }
        if let last, last.weightKg > 0 { return last.weightKg }
        guard let (max, share) = estimate(exercise.name.lowercased()), max > 0 else { return 20 }
        // Working weight for the reps (Epley turned round), at 90 % to leave a rep in hand.
        let working = max * share / (1 + Double(reps) / 30) * 0.9
        return Swift.max(2.5, (working / 2.5).rounded(.down) * 2.5)
    }

    /// Weight and reps for a plan item's sets today: progression from the last session of the
    /// exercise (step = the exercise's weight step, halved per side), else the starting weight.
    static func planned(_ item: PlanItem, exercise: Exercise, before workout: Workout) -> (Double, Int) {
        let last = exercise.previousSets(variant: item.variant, before: workout)
            .filter { $0.isDone && !$0.isWarmup }
        let step = (item.variant?.isPerSide ?? false) ? exercise.weightIncrement / 2 : exercise.weightIncrement
        if exercise.kind.usesWeight,
           let next = Progression.planned(last: last.map { (weightKg: $0.weightKg, reps: $0.reps) },
                                          minReps: item.reps, maxReps: item.repsMax, step: step) {
            return (next.weightKg, next.reps)
        }
        return (weight(for: exercise, variant: item.variant, reps: item.reps), item.reps)
    }

    /// Which max an exercise follows, and what share of it.
    private static func estimate(_ n: String) -> (Double, Double)? {
        let rules: [(Bool, Double, Double)] = [
            (n.contains("front squat"), squat, 0.8),
            (n.contains("leg press"), squat, 1.5),
            (n.contains("squat") && !n.contains("air"), squat, 1),
            (n.contains("stiff-legged") || n.contains("romanian"), deadlift, 0.6),
            (n.contains("deadlift"), deadlift, 1),
            (n.contains("close grip") && n.contains("bench"), bench, 0.85),
            (n.contains("incline barbell"), bench, 0.85),
            (n.contains("dumbbell") && n.contains("bench"), bench, 0.37),
            (n.contains("barbell bench"), bench, 1),
            (n.contains("overhead press") || n.contains("seated barbell press"), bench, 0.65),
            (n.contains("barbell row"), bench, 0.75),
            (n.contains("dumbbell press"), bench, 0.25),
        ]
        guard let rule = rules.first(where: { $0.0 }) else { return nil }
        return (rule.1, rule.2)
    }
}

extension Workout {
    /// Fills a new workout with a plan workout's exercises and their planned (grey) sets.
    func fill(from planned: PlanWorkout, in context: ModelContext) {
        planWorkoutName = planned.name
        var order = nextOrder
        for item in planned.orderedItems {
            guard let exercise = item.exercise else { continue }
            add(exercise, variant: item.variant, in: context)
            let (kg, reps) = StartingWeights.planned(item, exercise: exercise, before: self)
            for _ in 0..<max(item.sets, 1) {
                let set = SetEntry(workout: self, exercise: exercise, variant: item.variant,
                                   order: order, weightKg: kg, reps: reps)
                context.insert(set)
                order += 1
            }
        }
    }
}
