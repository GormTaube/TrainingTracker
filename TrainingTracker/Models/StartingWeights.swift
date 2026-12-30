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
            .max { (a: SetEntry, b: SetEntry) -> Bool in
                let first: Date = a.completedAt ?? a.workout?.date ?? .distantPast
                let second: Date = b.completedAt ?? b.workout?.date ?? .distantPast
                return first < second
            }
        if let last, last.weightKg > 0 { return last.weightKg }
        if exercise.kind == .bodyweightReps { return 0 }
        let halved = (variant?.isPerSide ?? false) && exercise.equipment == .machine
        let light = light(for: exercise.name) * (halved ? 0.5 : 1)
        guard let (max, share) = estimate(exercise.name.lowercased()), max > 0 else { return light }
        // Working weight for the reps (Epley turned round), at 90 % to leave a rep in hand.
        let working = max * share / (1 + Double(reps) / 30) * 0.9 * (halved ? 0.5 : 1)
        // A barbell is never lighter than the empty bar.
        return Swift.max(exercise.equipment == .barbell ? light : 2.5, (working / 2.5).rounded(.down) * 2.5)
    }

    /// Where an exercise starts when nothing is known (Gorm, 30 Dec: a light start by equipment):
    /// the empty bar, 5 kg dumbbells, 20 kg on leg machines, 10 kg on the rest.
    static func light(for name: String) -> Double {
        let n = name.lowercased()
        if n.contains("ez bar") || n.contains("ez-bar") { return 10 }
        // A 20 kg curl is a lot for a beginner: a light fixed bar.
        if n.contains("curl"), n.contains("barbell") { return 10 }
        return switch GymSettings.equipment(for: name) {
        case .barbell: GymSettings.barKg(for: name)
        case .dumbbell: 5
        case .machine: n.contains("leg ") || n.contains("squat") || n.contains("calf") ? 20 : 10
        case .other: 10
        }
    }

    /// Weight and reps for a plan item's sets today: progression from the last session of the
    /// exercise (step = the exercise's weight step, halved per side), else the starting weight.
    static func planned(_ item: PlanItem, exercise: Exercise, before workout: Workout) -> (Double, Int) {
        let last = exercise.previousSets(variant: item.variant, before: workout)
            .filter { $0.isDone && !$0.isWarmup }
        let step = (item.variant?.isPerSide ?? false) ? exercise.step / 2 : exercise.step
        let addsWeight = exercise.kind == .bodyweightReps ? last.contains { $0.weightKg > 0 } : exercise.kind.usesWeight
        if addsWeight,
           let next = Progression.planned(last: last.map { (weightKg: $0.weightKg, reps: $0.reps) },
                                          minReps: item.reps, maxReps: item.repsMax, step: step) {
            return (next.weightKg, next.reps)
        }
        return (weight(for: exercise, variant: item.variant, reps: item.reps), item.reps)
    }

    /// Which max an exercise follows, and what share of it.
    private static func estimate(_ n: String) -> (Double, Double)? {
        // Both ways of naming: "Incline Dumbbell Bench Press" and "Incline Bench Press (Dumbbell)".
        // Dumbbell shares are for one dumbbell.
        let one = n.contains("dumbbell") || n.contains("kettlebell")
        let bends = n.contains("stiff-leg") || n.contains("romanian")
        let press = n.contains("bench press")
        let rules: [(Bool, Double, Double)] = [
            (n.contains("goblet"), squat, 0.35),
            (n.contains("split squat"), squat, one ? 0.15 : 0.5),
            (n.contains("front squat"), squat, 0.8),
            (n.contains("leg press"), squat, 1.5),
            (n.contains("squat") && !n.contains("air") && !one, squat, 1),
            (bends, deadlift, one ? 0.25 : 0.6),
            (n.contains("deadlift") && !one, deadlift, 1),
            (press && one, bench, 0.37),
            (press && (n.contains("close grip") || n.contains("close-grip")), bench, 0.85),
            (press && n.contains("incline"), bench, 0.85),
            (press, bench, 1),
            (one && (n.contains("overhead press") || n.contains("shoulder press") || n.contains("arnold")
                     || n.contains("dumbbell press")), bench, 0.25),
            (n.contains("overhead press") || n.contains("seated barbell press"), bench, 0.65),
            ((n.contains("barbell row") || n.contains("bent-over row")) && !one, bench, 0.75),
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
        let gym = GymStore.gym(gymID.flatMap(UUID.init(uuidString:)))
        var swaps: [String] = []
        for item in planned.orderedItems {
            guard var exercise = item.exercise else { continue }
            var variant = item.variant
            // Not at this gym: the closest stand-in it has (Gorm, 27 Dec). The plan stays as it is.
            if let gym, gym.isMissing(exercise.name),
               let standIn = Self.standIn(for: exercise, at: gym, in: context) {
                swaps.append("\(exercise.name) → \(standIn.name)")
                exercise = standIn
                variant = nil
            }
            add(exercise, variant: variant, in: context)
            let (kg, reps) = exercise.persistentModelID == item.exercise?.persistentModelID
                ? StartingWeights.planned(item, exercise: exercise, before: self)
                : (StartingWeights.weight(for: exercise, variant: nil, reps: item.reps), item.reps)
            for _ in 0..<max(item.sets, 1) {
                let set = SetEntry(workout: self, exercise: exercise, variant: variant,
                                   order: order, weightKg: kg, reps: reps)
                context.insert(set)
                order += 1
            }
        }
        if !swaps.isEmpty { gymSwapNote = swaps.joined(separator: "\n") }
    }

    /// Another gym while the workout runs (Gorm, 29 Dec: tap its name). It becomes the last gym too.
    /// A plan workout with nothing logged that is still as the old gym made it is worked out again
    /// for the new one; anything logged or changed by hand stays as it is.
    func changeGym(to gym: Gym?, plan: PlanWorkout?, in context: ModelContext) {
        let old = GymStore.gym(gymID.flatMap(UUID.init(uuidString:)))
        gymID = gym?.id.uuidString
        gymName = gym?.name
        GymStore.currentID = gym?.id
        defer { try? context.save() }
        guard let plan, plan.name == planWorkoutName, !sets.contains(where: \.isDone) else { return }

        let expected = plan.orderedItems.compactMap { item -> ExerciseGroup.Key? in
            guard let exercise = item.exercise else { return nil }
            if let old, old.isMissing(exercise.name),
               let standIn = Self.standIn(for: exercise, at: old, in: context) {
                return ExerciseGroup.Key(exercise: standIn.persistentModelID, variant: nil)
            }
            return ExerciseGroup.Key(exercise: exercise.persistentModelID, variant: item.variant?.persistentModelID)
        }
        // Two items can share a stand-in; the workout lists it once.
        var wanted: [ExerciseGroup.Key] = []
        for key in expected where !wanted.contains(key) { wanted.append(key) }
        guard groups.map(\.id) == wanted else { return }

        for entry in entries { context.delete(entry) }
        for set in sets { context.delete(set) }
        entries = []
        sets = []
        gymSwapNote = nil
        fill(from: plan, in: context)
    }

    /// Same muscle group, available at the gym, closest name (Swap's likeness), then most used.
    static func standIn(for exercise: Exercise, at gym: Gym, in context: ModelContext) -> Exercise? {
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        return all
            .filter { $0.persistentModelID != exercise.persistentModelID
                && $0.category?.name == exercise.category?.name
                && !gym.isMissing($0.name) }
            .max { a, b in
                let (la, lb) = (a.likeness(to: exercise.name), b.likeness(to: exercise.name))
                if la != lb { return la < lb }
                return a.sets.count < b.sets.count
            }
    }
}
