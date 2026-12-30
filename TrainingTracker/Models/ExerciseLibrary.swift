import Foundation
import SwiftData

/// The exercises every new user starts with (Gorm, 30 Dec: about 100, named by the naming guide:
/// Modifier + Movement (Equipment), bodyweight without brackets).
///
/// Added once, on the first launch, and only when there are no exercises at all: a library that
/// came from an import stays as it is. The old and other names (`aliases`) let the built-in plans
/// and FitNotes imports land on these instead of making doubles.
enum ExerciseLibrary {
    struct Entry {
        let group: String
        let name: String
        let kind: TrackingKind
        /// "Single arm" / "Single leg": the per-side variant, if it is often done that way.
        let side: String?
        let aliases: [String]
    }

    static let addedKey = "library.added"

    /// Muscle groups in the order the chips show them.
    static let groups = ["Legs", "Back", "Chest", "Shoulders", "Biceps", "Triceps", "Underarms", "Abs", "Cardio"]

    private static func e(_ group: String, _ name: String, kind: TrackingKind = .weightReps,
                          side: String? = nil, _ aliases: String...) -> Entry {
        Entry(group: group, name: name, kind: kind, side: side, aliases: aliases)
    }

    static let legs: [Entry] = [
        e("Legs", "Squat (Barbell)", "Barbell Squat", "Back Squat"),
        e("Legs", "Front Squat (Barbell)", "Barbell Front Squat"),
        e("Legs", "Goblet Squat (Dumbbell)", "Dumbbell Goblet Squat"),
        e("Legs", "Squat (Smith Machine)", "Smith Machine Squat"),
        e("Legs", "Hack Squat (Machine)", "Hack Squat Machine", "Machine Hack Squat"),
        e("Legs", "Bulgarian Split Squat (Dumbbell)", "Dumbbell Bulgarian Split Squat"),
        e("Legs", "Lunge (Dumbbell)", "Dumbbell Lunge"),
        e("Legs", "Lunge (Barbell)", "Barbell Lunge"),
        e("Legs", "Step-Up (Dumbbell)", "Dumbbell Step Up"),
        e("Legs", "Leg Press (Machine)", side: "Single leg", "Leg Press"),
        e("Legs", "Leg Extension (Machine)", side: "Single leg", "Leg Extension", "Leg Extension Machine"),
        e("Legs", "Seated Leg Curl (Machine)", side: "Single leg", "Seated Leg Curl", "Seated Leg Curl Machine"),
        e("Legs", "Lying Leg Curl (Machine)", side: "Single leg", "Lying Leg Curl", "Lying Leg Curl Machine"),
        e("Legs", "Romanian Deadlift (Barbell)", "Romanian Deadlift", "RDL"),
        e("Legs", "Romanian Deadlift (Dumbbell)", "Dumbbell Romanian Deadlift"),
        e("Legs", "Stiff-Leg Deadlift (Barbell)", "Stiff-Legged Deadlift", "SLDL"),
        e("Legs", "Hip Thrust (Barbell)", "Barbell Hip Thrust"),
        e("Legs", "Glute Kickback (Cable)", side: "Single leg", "Cable Glute Kickback"),
        e("Legs", "Hip Abduction (Machine)", "Hip Abduction Machine", "Hip Abductor"),
        e("Legs", "Hip Adduction (Machine)", "Hip Adduction Machine", "Hip Adductor"),
        e("Legs", "Standing Calf Raise (Machine)", side: "Single leg", "Standing Calf Raise", "Standing Calf Raise Machine"),
        e("Legs", "Seated Calf Raise (Machine)", side: "Single leg", "Seated Calf Raise", "Seated Calf Raise Machine"),
    ]

    static let back: [Entry] = [
        e("Back", "Deadlift (Barbell)", "Deadlift", "Conventional Deadlift", "Barbell Deadlift"),
        e("Back", "Sumo Deadlift (Barbell)", "Sumo Deadlift"),
        e("Back", "Deadlift (Trap Bar)", "Trap Bar Deadlift", "Hex Bar Deadlift"),
        e("Back", "Bent-Over Row (Barbell)", "Barbell Row", "Bent Over Row"),
        e("Back", "Bent-Over Row (Dumbbell)", side: "Single arm", "Dumbbell Row"),
        e("Back", "T-Bar Row (Landmine)", "T-Bar Row"),
        e("Back", "Seated Row (Cable)", side: "Single arm", "Seated Cable Row", "Cable Row"),
        e("Back", "Seated Row (Machine)", side: "Single arm", "Seated Machine Row", "Machine Row"),
        e("Back", "Lat Pulldown (Cable)", side: "Single arm", "Lat Pulldown"),
        e("Back", "Close-Grip Lat Pulldown (Cable)", "Close Grip Lat Pulldown"),
        e("Back", "Straight-Arm Pulldown (Cable)", "Straight-Arm Cable Pushdown", "Straight Arm Pulldown"),
        e("Back", "Pull-Up", kind: .bodyweightReps, "Pull Up", "Pullup"),
        e("Back", "Chin-Up", kind: .bodyweightReps, "Chin Up", "Chinup"),
        e("Back", "Neutral-Grip Pull-Up", kind: .bodyweightReps, "Neutral Chin Up", "Neutral Grip Pull Up"),
        e("Back", "Back Extension", kind: .reps, "Hyperextension"),
        e("Back", "Good Morning (Barbell)", "Good Morning", "Barbell Good Morning"),
    ]

    static let chest: [Entry] = [
        e("Chest", "Bench Press (Barbell)", "Flat Barbell Bench Press", "Barbell Bench Press", "Bench Press"),
        e("Chest", "Bench Press (Dumbbell)", "Flat Dumbbell Bench Press", "Dumbbell Bench Press"),
        e("Chest", "Bench Press (Smith Machine)", "Smith Machine Bench Press"),
        e("Chest", "Incline Bench Press (Barbell)", "Incline Barbell Bench Press"),
        e("Chest", "Incline Bench Press (Dumbbell)", "Incline Dumbbell Bench Press", "Incline Dumbbell Press"),
        e("Chest", "Decline Bench Press (Barbell)", "Decline Barbell Bench Press"),
        e("Chest", "Chest Press (Machine)", "Machine Chest Press", "Chest Press Machine"),
        e("Chest", "Fly (Dumbbell)", "Flat Dumbbell Fly", "Dumbbell Flyes"),
        e("Chest", "Incline Fly (Dumbbell)", "Incline Dumbbell Fly"),
        e("Chest", "Fly (Cable)", "Cable Crossover", "Cable Fly"),
        e("Chest", "Low-to-High Fly (Cable)", "Cable Flies Under Standing"),
        e("Chest", "Fly (Machine)", "Pec Deck", "Machine Fly"),
        e("Chest", "Push-Up", kind: .reps, "Push Up", "Pushup"),
        e("Chest", "Chest Dip", kind: .bodyweightReps, "Parallel Bar Chest Dip"),
    ]

    static let shoulders: [Entry] = [
        e("Shoulders", "Overhead Press (Barbell)", "Overhead Press", "Military Press", "OHP"),
        e("Shoulders", "Seated Overhead Press (Barbell)", "Seated Barbell Press"),
        e("Shoulders", "Overhead Press (Dumbbell)", "Dumbbell Overhead Press"),
        e("Shoulders", "Seated Shoulder Press (Dumbbell)", "Seated Dumbbell Press"),
        e("Shoulders", "Shoulder Press (Machine)", "Machine Shoulder Press", "Shoulder Press Machine"),
        e("Shoulders", "Arnold Press (Dumbbell)", "Arnold Dumbbell Press", "Arnold Press"),
        e("Shoulders", "Lateral Raise (Dumbbell)", side: "Single arm", "Lateral Dumbbell Raise", "Side Raise", "Lateral Raise"),
        e("Shoulders", "Lateral Raise (Cable)", side: "Single arm", "Cable Lateral Raise"),
        e("Shoulders", "Lateral Raise (Machine)", "Machine Lateral Raise", "Lateral Machine Raise"),
        e("Shoulders", "Front Raise (Dumbbell)", side: "Single arm", "Front Dumbbell Raise", "Dumbbell Front Raise"),
        e("Shoulders", "Rear Delt Raise (Dumbbell)", "Rear Delt Dumbbell Raise", "Reverse Fly"),
        e("Shoulders", "Rear Delt Fly (Machine)", "Rear Delt Machine Fly", "Reverse Pec Deck"),
        e("Shoulders", "Face Pull (Cable)", "Cable Face Pull", "Face Pull"),
        e("Shoulders", "Upright Row (Barbell)", "Barbell Upright Row"),
        e("Shoulders", "Shrug (Barbell)", "Barbell Shrug"),
        e("Shoulders", "Shrug (Dumbbell)", "Dumbbell Shrug"),
    ]

    static let arms: [Entry] = [
        e("Biceps", "Curl (Barbell)", "Barbell Curl", "Biceps Curl"),
        e("Biceps", "Curl (EZ Bar)", "EZ-Bar Curl", "EZ Bar Curl"),
        e("Biceps", "Curl (Dumbbell)", side: "Single arm", "Dumbbell Curl"),
        e("Biceps", "Curl (Cable)", side: "Single arm", "Cable Curl"),
        e("Biceps", "Hammer Curl (Dumbbell)", side: "Single arm", "Dumbbell Hammer Curl", "Hammer Curl"),
        e("Biceps", "Hammer Curl (Cable)", "Cable Hammer Curl", "Rope Hammer Curl"),
        e("Biceps", "Incline Curl (Dumbbell)", "Seated Incline Dumbbell Curl", "Incline Dumbbell Curl"),
        e("Biceps", "Preacher Curl (EZ Bar)", "EZ-Bar Preacher Curl"),
        e("Biceps", "Preacher Curl (Dumbbell)", side: "Single arm", "Dumbbell Preacher Curl"),
        e("Biceps", "Preacher Curl (Machine)", "Machine Preacher Curl", "Preacher Curl Machine"),
        e("Biceps", "Concentration Curl (Dumbbell)", side: "Single arm", "Dumbbell Concentration Curl"),

        e("Triceps", "Triceps Pushdown (Cable)", side: "Single arm", "Rope Push Down", "V-Bar Push Down", "Rope Pushdown"),
        e("Triceps", "Overhead Triceps Extension (Cable)", side: "Single arm", "Cable Overhead Triceps Extension"),
        e("Triceps", "Overhead Triceps Extension (Dumbbell)", side: "Single arm", "Dumbbell Overhead Triceps Extension"),
        e("Triceps", "Cross-Body Triceps Extension (Cable)", "Cable Cross Triceps Extension"),
        e("Triceps", "Lying Triceps Extension (EZ Bar)", "EZ-Bar Skullcrusher", "Skull Crusher", "Lying Triceps Extension"),
        e("Triceps", "Close-Grip Bench Press (Barbell)", "Close Grip Barbell Bench Press"),
        e("Triceps", "Triceps Kickback (Dumbbell)", side: "Single arm", "Dumbbell Triceps Kickback"),
        e("Triceps", "Triceps Dip", kind: .bodyweightReps, "Parallel Bar Triceps Dip", "Dip"),
        e("Triceps", "Bench Dip", kind: .reps),

        e("Underarms", "Wrist Curl (Barbell)", "Barbell Wrist Curl"),
        e("Underarms", "Reverse Wrist Curl (Dumbbell)", "Dumbbell Reverse Wrist Curl"),
        e("Underarms", "Reverse Curl (EZ Bar)", "EZ-Bar Reverse Curl", "Reverse Curl"),
        e("Underarms", "Farmer's Walk (Dumbbell)", kind: .weightTime, "Farmer's Walk", "Farmers Walk"),
    ]

    static let absAndCardio: [Entry] = [
        e("Abs", "Crunch", kind: .reps),
        e("Abs", "Kneeling Crunch (Cable)", "Cable Crunch"),
        e("Abs", "Crunch (Machine)", "Ab Crunch Machine", "Machine Crunch"),
        e("Abs", "Hanging Leg Raise", kind: .reps),
        e("Abs", "Hanging Knee Raise", kind: .reps),
        e("Abs", "Lying Leg Raise", kind: .reps),
        e("Abs", "Russian Twist", kind: .reps),
        e("Abs", "Ab Wheel Rollout", kind: .reps, "Ab-Wheel Rollout"),
        e("Abs", "Plank", kind: .time),
        e("Abs", "Side Plank", kind: .time),

        e("Cardio", "Walk", kind: .distanceTime, "Walking"),
        e("Cardio", "Run", kind: .distanceTime, "Running", "Running (Outdoor)"),
        e("Cardio", "Treadmill", kind: .distanceTime, "Running (Treadmill)"),
        e("Cardio", "Bike", kind: .distanceTime, "Cycling", "Stationary Bike"),
        e("Cardio", "Rowing Machine", kind: .distanceTime, "Rower"),
        e("Cardio", "Cross Trainer", kind: .distanceTime, "Elliptical", "Elliptical Trainer"),
        e("Cardio", "Stair Climber", kind: .time, "Stairmaster"),
    ]

    static let all: [Entry] = legs + back + chest + shoulders + arms + absAndCardio

    /// Lower-case name or alias → the entry.
    private static let byName: [String: Entry] = {
        var result: [String: Entry] = [:]
        for entry in all { result[entry.name.lowercased()] = entry }
        for entry in all {
            for alias in entry.aliases where result[alias.lowercased()] == nil { result[alias.lowercased()] = entry }
        }
        return result
    }()

    static func entry(for name: String) -> Entry? {
        byName[name.trimmingCharacters(in: .whitespaces).lowercased()]
    }

    /// The names an exercise can already be saved under, the given one first.
    static func names(for name: String) -> [String] {
        guard let entry = entry(for: name) else { return [name] }
        return [name, entry.name] + entry.aliases
    }

    /// First launch: puts the library in when there is nothing yet.
    static func addIfEmpty(in context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: addedKey),
              let count = try? context.fetchCount(FetchDescriptor<Exercise>()), count == 0 else { return }
        insert(all, in: context)
        // Only remembered once it is really saved.
        do {
            try context.save()
            UserDefaults.standard.set(true, forKey: addedKey)
        } catch { context.rollback() }
    }

    /// Settings > Add common exercises (Gorm, 30 Dec): only the ones missing. An exercise saved
    /// under one of the other names ("Flat Barbell Bench Press") counts as there. Returns how many.
    static func addMissing(in context: ModelContext) -> Int {
        let there = Set(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map(\.name)
            .map { (entry(for: $0)?.name ?? $0).lowercased() })
        let missing = all.filter { !there.contains($0.name.lowercased()) }
        insert(missing, in: context)
        do { try context.save() } catch {
            context.rollback()
            return 0
        }
        return missing.count
    }

    private static func insert(_ entries: [Entry], in context: ModelContext) {
        var made: [String: ExerciseCategory] = [:]
        let old = (try? context.fetch(FetchDescriptor<ExerciseCategory>())) ?? []
        for category in old { made[category.name.lowercased()] = category }
        if made["underarms"] == nil { made["underarms"] = made["forearms"] }
        var order = (old.map(\.sortOrder).max() ?? -1) + 1
        for name in groups where made[name.lowercased()] == nil && entries.contains(where: { $0.group == name }) {
            let category = ExerciseCategory(name: name, sortOrder: order)
            order += 1
            context.insert(category)
            made[name.lowercased()] = category
        }
        for entry in entries {
            let exercise = Exercise(name: entry.name, category: made[entry.group.lowercased()], kind: entry.kind)
            context.insert(exercise)
            if let side = entry.side {
                context.insert(Variant(name: side, isPerSide: true, exercise: exercise))
            }
        }
    }
}
