import Foundation
import SwiftData

/// What an exercise records for each set.
enum TrackingKind: String, Codable, CaseIterable, Identifiable {
    case weightReps
    case reps
    /// Pull-ups and dips (Gorm, 30 Dec): reps with added weight, 0 for bodyweight only.
    case bodyweightReps
    case weightTime
    case time
    case distanceTime

    var id: String { rawValue }

    var label: String {
        switch self {
        case .weightReps: "Weight and reps"
        case .reps: "Reps only"
        case .bodyweightReps: "Added weight and reps"
        case .weightTime: "Weight and time"
        case .time: "Time only"
        case .distanceTime: "Distance and time"
        }
    }

    var usesWeight: Bool { self == .weightReps || self == .bodyweightReps || self == .weightTime }
    var usesReps: Bool { self == .weightReps || self == .bodyweightReps || self == .reps }
    var usesTime: Bool { self == .weightTime || self == .time || self == .distanceTime }
    var usesDistance: Bool { self == .distanceTime }
}

@Model
final class ExerciseCategory {
    var name: String
    var sortOrder: Int
    @Relationship(deleteRule: .nullify, inverse: \Exercise.category)
    var exercises: [Exercise] = []

    init(name: String, sortOrder: Int = 0) {
        self.name = name
        self.sortOrder = sortOrder
    }
}

@Model
final class Exercise {
    var name: String
    var category: ExerciseCategory?
    var kindRaw: String
    var defaultRestSeconds: Int
    var weightIncrement: Double
    /// True once the step was set on the exercise's edit card; until then it follows the gym
    /// settings for its kit (barbell, dumbbell, machine).
    var customStep: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \Variant.exercise)
    var variants: [Variant] = []
    @Relationship(deleteRule: .cascade, inverse: \SetEntry.exercise)
    var sets: [SetEntry] = []
    /// "Clear records" on the exercise page: Best only counts sets from this date on.
    var recordsResetAt: Date? = nil
    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.exercise)
    var workoutEntries: [WorkoutExercise] = []
    /// Note and machine-settings pictures for the exercise.
    @Relationship(deleteRule: .cascade, inverse: \Photo.exercise)
    var photos: [Photo] = []
    /// One per gym (see MachineSetting).
    @Relationship(deleteRule: .cascade, inverse: \MachineSetting.exercise)
    var machineSettings: [MachineSetting] = []
    /// The logger's banner, for every gym. Off after "Don't show again"; the switch is on the
    /// exercise's Machine settings page (Gorm, 29 Dec).
    var showsMachineSetting: Bool = true
    @Relationship(deleteRule: .cascade, inverse: \ExerciseNote.exercise)
    var workoutNotes: [ExerciseNote] = []
    @Relationship(deleteRule: .cascade, inverse: \PlanItem.exercise)
    var planItems: [PlanItem] = []

    init(name: String,
         category: ExerciseCategory? = nil,
         kind: TrackingKind = .weightReps,
         defaultRestSeconds: Int = 120,
         weightIncrement: Double = 2.5) {
        self.name = name
        self.category = category
        self.kindRaw = kind.rawValue
        self.defaultRestSeconds = defaultRestSeconds
        self.weightIncrement = weightIncrement
    }

    /// Weight step for steppers and progression: its own, or the gym's for its kit.
    /// The current gym's step for this exercise, else its own, else the kit's.
    var step: Double {
        if let own = GymStore.current?.exercises[name]?.step { return own }
        return customStep ? weightIncrement : GymSettings.step(for: name)
    }

    var equipment: GymSettings.Equipment { GymSettings.equipment(for: name) }

    var kind: TrackingKind {
        get { TrackingKind(rawValue: kindRaw) ?? .weightReps }
        set { kindRaw = newValue.rawValue }
    }

    var sortedVariants: [Variant] { variants.sorted { $0.name < $1.name } }
}

/// A way of doing an exercise, e.g. "Single arm". Sets logged on a per-side
/// variant store the weight for one side.
@Model
final class Variant {
    var name: String
    var isPerSide: Bool
    var exercise: Exercise?
    @Relationship(deleteRule: .nullify, inverse: \SetEntry.variant)
    var sets: [SetEntry] = []
    @Relationship(deleteRule: .nullify, inverse: \WorkoutExercise.variant)
    var workoutEntries: [WorkoutExercise] = []
    @Relationship(deleteRule: .nullify, inverse: \PlanItem.variant)
    var planItems: [PlanItem] = []

    init(name: String, isPerSide: Bool = true, exercise: Exercise? = nil) {
        self.name = name
        self.isPerSide = isPerSide
        self.exercise = exercise
    }
}

@Model
final class Workout {
    /// The training day (start time for live workouts, midnight for imported days).
    var date: Date
    /// Set by START. Empty for imported days.
    var startedAt: Date?
    /// Set by FINISH. Empty for imported days.
    var finishedAt: Date?
    /// True between START and FINISH.
    var isActive: Bool
    var isImported: Bool
    /// When the import that brought this day in ran (for "Delete last import").
    var importedAt: Date? = nil
    /// The plan workout it was started from ("Push A"); names the day in History.
    var planWorkoutName: String? = nil
    /// The gym it was done at (Gorm, 27 Dec; optional): Gym.id as text, and its name then.
    var gymID: String? = nil
    var gymName: String? = nil
    /// Exercises the gym doesn't have that were swapped when the plan workout started
    /// ("Leg Press → Hack Squat"), shown on the workout until dismissed.
    var gymSwapNote: String? = nil
    var savedToHealth: Bool
    var notes: String
    @Relationship(deleteRule: .cascade, inverse: \SetEntry.workout)
    var sets: [SetEntry] = []
    /// Exercises added to a live workout, so they stay listed before any set is logged.
    /// Cleared when the workout ends: from then on the logged sets alone make the groups.
    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
    var entries: [WorkoutExercise] = []
    /// Notes on a whole exercise in this workout (the speech bubble on the logger's Sets row).
    @Relationship(deleteRule: .cascade, inverse: \ExerciseNote.workout)
    var exerciseNotes: [ExerciseNote] = []
    /// Pictures on the workout's note.
    @Relationship(deleteRule: .cascade, inverse: \Photo.workout)
    var photos: [Photo] = []

    init(date: Date,
         startedAt: Date? = nil,
         finishedAt: Date? = nil,
         isActive: Bool = false,
         isImported: Bool = false,
         notes: String = "") {
        self.date = date
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.isActive = isActive
        self.isImported = isImported
        self.savedToHealth = false
        self.notes = notes
    }

    var duration: TimeInterval? {
        guard let startedAt, let finishedAt else { return nil }
        return finishedAt.timeIntervalSince(startedAt)
    }

    var nextOrder: Int { (sets.map(\.order).max() ?? -1) + 1 }
}

/// An exercise added to a live workout (see Workout.entries).
@Model
final class WorkoutExercise {
    var workout: Workout?
    var exercise: Exercise?
    var variant: Variant?
    var order: Int

    init(exercise: Exercise?, variant: Variant?, order: Int) {
        self.exercise = exercise
        self.variant = variant
        self.order = order
    }
}

@Model
final class SetEntry {
    var workout: Workout?
    var exercise: Exercise?
    var variant: Variant?
    var order: Int
    /// Kilograms. For per-side variants this is the weight for one side.
    var weightKg: Double
    var reps: Int
    var seconds: Int
    var distanceMeters: Double
    var isWarmup: Bool
    var isDone: Bool
    var notes: String
    var completedAt: Date?
    /// Pictures on the set's note.
    @Relationship(deleteRule: .cascade, inverse: \Photo.setEntry)
    var photos: [Photo] = []

    init(workout: Workout?,
         exercise: Exercise?,
         variant: Variant?,
         order: Int,
         weightKg: Double = 0,
         reps: Int = 0,
         seconds: Int = 0,
         distanceMeters: Double = 0,
         isWarmup: Bool = false,
         isDone: Bool = false,
         notes: String = "") {
        self.workout = workout
        self.exercise = exercise
        self.variant = variant
        self.order = order
        self.weightKg = weightKg
        self.reps = reps
        self.seconds = seconds
        self.distanceMeters = distanceMeters
        self.isWarmup = isWarmup
        self.isDone = isDone
        self.notes = notes
    }

    /// Estimated one-rep max (Epley). Zero when there is no weight or reps.
    var estimatedOneRepMax: Double {
        guard weightKg > 0, reps > 0 else { return 0 }
        return reps == 1 ? weightKg : weightKg * (1 + Double(reps) / 30)
    }
}

@Model
final class BodyMeasurement {
    var date: Date
    /// "Weight", "Height", ...
    var kind: String
    var value: Double
    var unit: String
    var notes: String
    /// Set on entries that came from an import (for "Delete last import").
    var importedAt: Date? = nil
    /// The Apple Health sample this entry was read from or saved as (see BodySync).
    var healthID: String? = nil
    /// Read from Health, where another app or a scale saved it: shown with an "Apple Health" tag.
    var fromHealth: Bool = false
    /// Progress pictures taken with this entry (usually a Weight entry).
    @Relationship(deleteRule: .cascade, inverse: \Photo.bodyEntry)
    var photos: [Photo] = []

    init(date: Date, kind: String, value: Double, unit: String, notes: String = "") {
        self.date = date
        self.kind = kind
        self.value = value
        self.unit = unit
        self.notes = notes
    }
}

// MARK: - Grouping helpers

/// The sets of one exercise + variant inside a workout.
struct ExerciseGroup: Identifiable {
    struct Key: Hashable {
        let exercise: PersistentIdentifier
        let variant: PersistentIdentifier?
    }

    let id: Key
    let exercise: Exercise
    let variant: Variant?
    let sets: [SetEntry]

    /// Name and, for the line under it, equipment and variant.
    var shown: ExerciseName { ExerciseName(exercise.name, variant: variant?.name) }

    var title: String {
        if let variant { return "\(exercise.name) · \(variant.name)" }
        return exercise.name
    }
}

extension Workout {
    /// What Home calls the workout: the plan workout's name, else what's trained.
    var shownName: String {
        if let planWorkoutName, !planWorkoutName.isEmpty { return planWorkoutName }
        return autoName
    }

    /// Names for workouts without a plan (Gorm, 29 Dec): Push, Pull, Arms, Upper body, Full body,
    /// or the one or two muscle groups trained. Abs and cardio only count when little else is there.
    var autoName: String {
        var all: [String] = []
        for group in groups {
            let name = group.exercise.category?.name ?? "Other"
            if !all.contains(name) { all.append(name) }
        }
        let core = all.filter { $0 != "Abs" && $0 != "Cardio" }
        guard !all.isEmpty else { return "Workout" }
        guard !core.isEmpty else { return all.joined(separator: " & ") }
        if core.count == 1 { return all.contains("Abs") ? core[0] + " & Abs" : core[0] }
        let trained = Set(core)
        let lowerArms: Set<String> = ["Forearms", "Underarms"]
        if trained.isSubset(of: lowerArms.union(["Biceps", "Triceps"])) { return "Arms" }
        if trained.contains("Chest"), trained.isSubset(of: ["Chest", "Shoulders", "Triceps"]) { return "Push" }
        if trained.contains("Back"), trained.isSubset(of: lowerArms.union(["Back", "Biceps"])) { return "Pull" }
        if core.count == 2 { return core.joined(separator: " & ") }
        return trained.contains("Legs") ? "Full body" : "Upper body"
    }

    /// Sets grouped by exercise and variant, in the order they were first added.
    var groups: [ExerciseGroup] {
        var order: [ExerciseGroup.Key] = []
        var buckets: [ExerciseGroup.Key: [SetEntry]] = [:]
        var added: [ExerciseGroup.Key: (Exercise, Variant?)] = [:]
        // Added exercises first, in the order they were added, even with no sets yet.
        if isActive {
            for entry in entries.sorted(by: { $0.order < $1.order }) {
                guard let exercise = entry.exercise else { continue }
                let key = ExerciseGroup.Key(exercise: exercise.persistentModelID,
                                            variant: entry.variant?.persistentModelID)
                if added[key] == nil { order.append(key) }
                added[key] = (exercise, entry.variant)
            }
        }
        for set in sets.sorted(by: { $0.order < $1.order }) {
            guard let exercise = set.exercise else { continue }
            let key = ExerciseGroup.Key(exercise: exercise.persistentModelID,
                                        variant: set.variant?.persistentModelID)
            if buckets[key] == nil && added[key] == nil { order.append(key) }
            buckets[key, default: []].append(set)
        }
        return order.compactMap { key in
            let sets = buckets[key] ?? []
            if let first = sets.first, let exercise = first.exercise {
                return ExerciseGroup(id: key, exercise: exercise, variant: first.variant, sets: sets)
            }
            guard let pair = added[key] else { return nil }
            return ExerciseGroup(id: key, exercise: pair.0, variant: pair.1, sets: [])
        }
    }

    /// Keeps an exercise in the live workout's list (no-op if it is already there).
    func add(_ exercise: Exercise, variant: Variant?, in context: ModelContext) {
        let present = entries.contains {
            $0.exercise?.persistentModelID == exercise.persistentModelID
                && $0.variant?.persistentModelID == variant?.persistentModelID
        }
        guard !present else { return }
        let entry = WorkoutExercise(exercise: exercise, variant: variant,
                                    order: (entries.map(\.order).max() ?? -1) + 1)
        context.insert(entry)
        entry.workout = self
    }

    /// The live workout's exercises in a new order (long press and drag; Gorm, 30 Dec). The plan
    /// keeps its own order. Sets follow, so the finished workout keeps it too.
    func reorder(_ keys: [ExerciseGroup.Key], in context: ModelContext) {
        let byKey = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var place = 0
        for (order, key) in keys.enumerated() {
            guard let group = byKey[key] else { continue }
            add(group.exercise, variant: group.variant, in: context)
            for entry in entries where entry.exercise?.persistentModelID == key.exercise
                && entry.variant?.persistentModelID == key.variant { entry.order = order }
            for set in group.sets {
                set.order = place
                place += 1
            }
        }
        try? context.save()
    }

    /// Swaps an exercise for today only (the plan stays as it is): the new one takes the old
    /// one's place in the list and its unlogged sets, with weights worked out again. Sets
    /// already logged stay with the old exercise, which then stays in the list too.
    func swap(_ old: Exercise, variant oldVariant: Variant?, to exercise: Exercise, variant: Variant?,
              in context: ModelContext) {
        let same: (Exercise?, Variant?) -> Bool = { e, v in
            e?.persistentModelID == old.persistentModelID && v?.persistentModelID == oldVariant?.persistentModelID
        }
        let oldSets = sets.filter { same($0.exercise, $0.variant) }
        let pending = oldSets.filter { !$0.isDone }
        let keepsOld = oldSets.contains(where: \.isDone)
        let entry = entries.first { same($0.exercise, $0.variant) }
        let present = entries.contains {
            $0.exercise?.persistentModelID == exercise.persistentModelID
                && $0.variant?.persistentModelID == variant?.persistentModelID
        }
        if let entry, !keepsOld, !present {
            entry.exercise = exercise
            entry.variant = variant
        } else if !present {
            let at = (entry?.order ?? (entries.map(\.order).max() ?? -1)) + 1
            for other in entries where other.order >= at { other.order += 1 }
            let added = WorkoutExercise(exercise: exercise, variant: variant, order: at)
            context.insert(added)
            added.workout = self
        }
        if let entry, !keepsOld, present { context.delete(entry) }
        for set in pending {
            set.exercise = exercise
            set.variant = variant
            set.weightKg = exercise.kind.usesWeight
                ? StartingWeights.weight(for: exercise, variant: variant, reps: set.reps) : 0
        }
    }

    /// Total kg lifted (weight × reps) over done sets. Per-side sets count both sides.
    var volume: Double {
        sets.filter(\.isDone).reduce(0) { total, set in
            let sides: Double = (set.variant?.isPerSide ?? false) ? 2 : 1
            return total + set.weightKg * Double(set.reps) * sides
        }
    }
}

extension Exercise {
    /// Sets from the most recent earlier training day for this exercise + variant.
    func previousSets(variant: Variant?, before workout: Workout) -> [SetEntry] {
        let variantID = variant?.persistentModelID
        let candidates = sets.filter { set in
            guard let w = set.workout else { return false }
            return w.persistentModelID != workout.persistentModelID
                && w.date < workout.date
                && set.variant?.persistentModelID == variantID
        }
        // Machines and cables differ between gyms: at a gym, last time at that gym counts first.
        var pool = candidates
        if let gym = workout.gymID, GymSettings.equipment(for: name) == .machine {
            let here = candidates.filter { $0.workout?.gymID == gym }
            if !here.isEmpty { pool = here }
        }
        guard let latest = pool.compactMap({ $0.workout?.date }).max() else { return [] }
        return pool
            .filter { $0.workout?.date == latest }
            .sorted { $0.order < $1.order }
    }

    /// Suggested weight and reps for today, from the last session's working sets.
    func suggestion(variant: Variant?, before workout: Workout) -> Suggestion? {
        guard kind.usesReps else { return nil }
        let last = previousSets(variant: variant, before: workout).filter { !$0.isWarmup }
        let step = (variant?.isPerSide ?? false) ? self.step / 2 : self.step
        // Pull-ups done without added weight go up in reps, not from 0 to 2.5 kg.
        let weighted = kind == .bodyweightReps ? last.contains { $0.weightKg > 0 } : kind.usesWeight
        return Progression.suggest(last: last.map { (weightKg: $0.weightKg, reps: $0.reps) },
                                   step: step,
                                   usesWeight: weighted)
    }

    /// Best estimated 1RM for this exercise + variant before the given date.
    func bestOneRepMax(variant: Variant?, before date: Date) -> Double {
        let variantID = variant?.persistentModelID
        return sets
            .filter { ($0.workout?.date ?? .distantFuture) < date && $0.variant?.persistentModelID == variantID }
            .map(\.estimatedOneRepMax)
            .max() ?? 0
    }
}

extension Double {
    /// "80", "82.5", "1.25"
    var clean: String { formatted(.number.locale(.werks).precision(.fractionLength(0...2))) }
}

extension SetEntry {
    /// Short text such as "80 × 8", "12 reps" or "1:00".
    var summary: String {
        let kind = exercise?.kind ?? .weightReps
        var parts: [String] = []
        if kind.usesWeight { parts.append("\(weightKg.clean) kg") }
        if kind.usesReps { parts.append(kind.usesWeight ? "× \(reps)" : "\(reps) reps") }
        if kind.usesDistance { parts.append("\(distanceMeters.clean) m") }
        if kind.usesTime { parts.append(Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))) }
        return parts.joined(separator: " ")
    }
}

// MARK: - Records and trends

/// Today's top weight compared with last session's.
enum Trend {
    case up, same, down
}

extension Exercise {
    /// Heaviest weight logged for this exercise + variant before the given date.
    func bestWeight(variant: Variant?, before date: Date) -> Double {
        let variantID = variant?.persistentModelID
        return sets
            .filter { ($0.workout?.date ?? .distantFuture) < date && $0.variant?.persistentModelID == variantID }
            .map(\.weightKg)
            .max() ?? 0
    }
}

extension Workout {
    /// The sets of one exercise + variant in this workout, in order.
    func group(_ exercise: Exercise, _ variant: Variant?) -> ExerciseGroup {
        let variantID = variant?.persistentModelID
        let matching = sets
            .filter { $0.exercise?.persistentModelID == exercise.persistentModelID
                && $0.variant?.persistentModelID == variantID }
            .sorted { $0.order < $1.order }
        return ExerciseGroup(id: .init(exercise: exercise.persistentModelID, variant: variantID),
                             exercise: exercise, variant: variant, sets: matching)
    }
}

extension ExerciseGroup {
    /// The record set: the first done set at today's top weight, when that beats every earlier day.
    /// Exercises with no earlier history get no record.
    func recordSet(in workout: Workout) -> SetEntry? {
        let done = sets.filter { $0.isDone && $0.weightKg > 0 }
        guard let top = done.map(\.weightKg).max() else { return nil }
        let before = exercise.bestWeight(variant: variant, before: workout.date)
        guard before > 0, top > before else { return nil }
        return done.first { $0.weightKg == top }
    }

    /// Up when today's top weight beats last session's, same when equal.
    func trend(in workout: Workout) -> Trend? {
        let previous = exercise.previousSets(variant: variant, before: workout)
        guard let before = previous.map(\.weightKg).max(),
              let today = sets.filter(\.isDone).map(\.weightKg).max() else { return nil }
        if today > before { return .up }
        if today < before { return .down }
        return .same
    }
}

extension Locale {
    /// Numbers always use a decimal point and comma thousands ("47.5", "9,840"), whatever the
    /// phone's region (Gorm, 19 Dec: "Always use point").
    static let werks = Locale(identifier: "en_US")
}
