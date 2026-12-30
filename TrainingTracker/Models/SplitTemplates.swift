import Foundation
import SwiftData

/// A ready-made split. Choosing one copies it into a Plan the user can then change freely.
/// Exercise names follow FitNotes 2 (and so Gorm's imported library); missing ones are created.
struct SplitTemplate: Identifiable {
    struct Item {
        let category: String
        let exercise: String
        let sets: Int
        let reps: Int
    }

    struct Day {
        let name: String
        let items: [Item]
    }

    let name: String
    let about: String
    let cadence: Cadence
    let days: [Day]

    var id: String { name }
}

private func i(_ category: String, _ exercise: String, _ sets: Int, _ reps: Int) -> SplitTemplate.Item {
    .init(category: category, exercise: exercise, sets: sets, reps: reps)
}

extension SplitTemplate {
    static let all: [SplitTemplate] = [
        SplitTemplate(
            name: "Full Body",
            about: "Two full-body workouts taken in turn. Good for three sessions a week.",
            cadence: .everyOtherDay,
            days: [
                Day(name: "Full Body A", items: [
                    i("Legs", "Barbell Squat", 3, 8),
                    i("Chest", "Flat Barbell Bench Press", 3, 8),
                    i("Back", "Barbell Row", 3, 8),
                    i("Shoulders", "Lateral Dumbbell Raise", 3, 12),
                    i("Biceps", "Barbell Curl", 2, 10),
                ]),
                Day(name: "Full Body B", items: [
                    i("Back", "Deadlift", 3, 5),
                    i("Shoulders", "Overhead Press", 3, 8),
                    i("Back", "Lat Pulldown", 3, 10),
                    i("Legs", "Seated Leg Curl", 3, 10),
                    i("Triceps", "Rope Push Down", 3, 12),
                ]),
            ]),
        SplitTemplate(
            name: "Upper / Lower",
            about: "Upper body and lower body days in turn, each twice a week.",
            cadence: .four,
            days: [
                Day(name: "Upper A", items: [
                    i("Chest", "Flat Barbell Bench Press", 4, 6),
                    i("Back", "Barbell Row", 4, 6),
                    i("Shoulders", "Seated Dumbbell Press", 3, 10),
                    i("Back", "Lat Pulldown", 3, 10),
                    i("Biceps", "Dumbbell Curl", 3, 12),
                    i("Triceps", "V-Bar Push Down", 3, 12),
                ]),
                Day(name: "Lower A", items: [
                    i("Legs", "Barbell Squat", 4, 6),
                    i("Legs", "Stiff-Legged Deadlift", 3, 8),
                    i("Legs", "Leg Extension", 3, 12),
                    i("Legs", "Seated Leg Curl", 3, 12),
                    i("Legs", "Seated Calf Raise", 4, 15),
                ]),
                Day(name: "Upper B", items: [
                    i("Chest", "Incline Dumbbell Bench Press", 3, 10),
                    i("Back", "Seated Cable Row", 3, 10),
                    i("Shoulders", "Overhead Press", 3, 8),
                    i("Back", "Neutral Chin Up", 3, 8),
                    i("Shoulders", "Lateral Dumbbell Raise", 3, 15),
                    i("Biceps", "Dumbbell Hammer Curl", 3, 12),
                ]),
                Day(name: "Lower B", items: [
                    i("Back", "Deadlift", 3, 5),
                    i("Legs", "Leg Press", 3, 10),
                    i("Legs", "Dumbbell Lunge", 3, 10),
                    i("Legs", "Seated Leg Curl", 3, 12),
                    i("Abs", "Cable Crunch", 3, 15),
                ]),
            ]),
        SplitTemplate(
            name: "Push / Pull / Legs",
            about: "Pressing, pulling and leg days in turn. Run it three or six days a week.",
            cadence: .everyDay,
            days: [
                Day(name: "Push", items: [
                    i("Chest", "Flat Barbell Bench Press", 4, 8),
                    i("Chest", "Incline Dumbbell Bench Press", 3, 10),
                    i("Shoulders", "Seated Dumbbell Press", 3, 10),
                    i("Shoulders", "Lateral Dumbbell Raise", 3, 15),
                    i("Triceps", "V-Bar Push Down", 3, 12),
                    i("Triceps", "Cable Overhead Triceps Extension", 3, 12),
                ]),
                Day(name: "Pull", items: [
                    i("Back", "Deadlift", 3, 5),
                    i("Back", "Lat Pulldown", 3, 10),
                    i("Back", "Seated Cable Row", 3, 10),
                    i("Shoulders", "Cable Face Pull", 3, 15),
                    i("Biceps", "Barbell Curl", 3, 10),
                    i("Biceps", "Dumbbell Hammer Curl", 3, 12),
                ]),
                Day(name: "Legs", items: [
                    i("Legs", "Barbell Squat", 4, 8),
                    i("Legs", "Stiff-Legged Deadlift", 3, 10),
                    i("Legs", "Leg Extension", 3, 12),
                    i("Legs", "Seated Leg Curl", 3, 12),
                    i("Legs", "Seated Calf Raise", 4, 15),
                ]),
            ]),
        SplitTemplate(
            name: "Push-Pull, Legs",
            about: "Upper-body push-pull days and leg days, every other day.",
            cadence: .everyOtherDay,
            days: [
                Day(name: "Push-Pull A", items: [
                    i("Chest", "Flat Barbell Bench Press", 4, 8),
                    i("Back", "Lat Pulldown", 4, 10),
                    i("Shoulders", "Lateral Dumbbell Raise", 3, 15),
                    i("Triceps", "V-Bar Push Down", 3, 12),
                    i("Biceps", "Seated Incline Dumbbell Curl", 3, 12),
                ]),
                Day(name: "Legs A", items: [
                    i("Legs", "Barbell Squat", 4, 8),
                    i("Legs", "Leg Extension", 3, 12),
                    i("Legs", "Seated Leg Curl", 3, 12),
                    i("Legs", "Seated Calf Raise", 4, 15),
                ]),
                Day(name: "Push-Pull B", items: [
                    i("Chest", "Incline Barbell Bench Press", 4, 8),
                    i("Back", "Barbell Row", 4, 8),
                    i("Shoulders", "Seated Dumbbell Press", 3, 10),
                    i("Shoulders", "Rear Delt Dumbbell Raise", 3, 15),
                    i("Biceps", "Dumbbell Preacher Curl", 3, 12),
                ]),
                Day(name: "Legs B", items: [
                    i("Legs", "Barbell Front Squat", 4, 6),
                    i("Legs", "Stiff-Legged Deadlift", 3, 10),
                    i("Legs", "Leg Extension, Single Leg", 3, 12),
                    i("Legs", "Seated Calf Raise", 4, 15),
                ]),
                Day(name: "Push-Pull C", items: [
                    i("Chest", "Flat Dumbbell Bench Press", 3, 10),
                    i("Back", "Straight-Arm Cable Pushdown", 3, 12),
                    i("Shoulders", "Overhead Press", 3, 8),
                    i("Chest", "Cable Flies Under Standing", 3, 12),
                    i("Triceps", "Cable Cross Triceps Extension", 3, 12),
                ]),
            ]),
        SplitTemplate(
            name: "Bro-split",
            about: "One muscle group a day, five days a week.",
            cadence: .five,
            days: [
                Day(name: "Chest", items: [
                    i("Chest", "Flat Barbell Bench Press", 4, 8),
                    i("Chest", "Incline Barbell Bench Press", 3, 10),
                    i("Chest", "Flat Dumbbell Fly", 3, 12),
                    i("Chest", "Cable Flies Under Standing", 3, 15),
                ]),
                Day(name: "Back", items: [
                    i("Back", "Deadlift", 3, 5),
                    i("Back", "Lat Pulldown", 4, 10),
                    i("Back", "Barbell Row", 3, 8),
                    i("Back", "Seated Cable Row", 3, 12),
                ]),
                Day(name: "Shoulders", items: [
                    i("Shoulders", "Overhead Press", 4, 8),
                    i("Shoulders", "Lateral Dumbbell Raise", 4, 15),
                    i("Shoulders", "Rear Delt Dumbbell Raise", 3, 15),
                    i("Shoulders", "Barbell Shrug", 3, 12),
                ]),
                Day(name: "Arms", items: [
                    i("Biceps", "Barbell Curl", 3, 10),
                    i("Triceps", "Close Grip Barbell Bench Press", 3, 8),
                    i("Biceps", "Dumbbell Hammer Curl", 3, 12),
                    i("Triceps", "Rope Push Down", 3, 12),
                    i("Biceps", "Dumbbell Preacher Curl", 3, 12),
                ]),
                Day(name: "Legs", items: [
                    i("Legs", "Barbell Squat", 4, 8),
                    i("Legs", "Leg Press", 3, 12),
                    i("Legs", "Leg Extension", 3, 12),
                    i("Legs", "Seated Leg Curl", 3, 12),
                    i("Legs", "Seated Calf Raise", 4, 15),
                ]),
            ]),
        SplitTemplate(
            name: "Arnold-split",
            about: "Chest and back, shoulders and arms, then legs. Twice through in six days.",
            cadence: .six,
            days: [
                Day(name: "Chest & Back", items: [
                    i("Chest", "Flat Barbell Bench Press", 4, 8),
                    i("Back", "Neutral Chin Up", 4, 8),
                    i("Chest", "Incline Dumbbell Bench Press", 3, 10),
                    i("Back", "Barbell Row", 3, 10),
                    i("Chest", "Flat Dumbbell Fly", 3, 12),
                ]),
                Day(name: "Shoulders & Arms", items: [
                    i("Shoulders", "Arnold Dumbbell Press", 4, 10),
                    i("Shoulders", "Lateral Dumbbell Raise", 3, 15),
                    i("Biceps", "Barbell Curl", 3, 10),
                    i("Triceps", "Close Grip Barbell Bench Press", 3, 10),
                    i("Biceps", "Seated Incline Dumbbell Curl", 3, 12),
                    i("Triceps", "Dumbbell Overhead Triceps Extension", 3, 12),
                ]),
                Day(name: "Legs", items: [
                    i("Legs", "Barbell Squat", 4, 8),
                    i("Legs", "Stiff-Legged Deadlift", 3, 10),
                    i("Legs", "Dumbbell Lunge", 3, 12),
                    i("Legs", "Seated Calf Raise", 4, 15),
                    i("Abs", "Cable Crunch", 3, 15),
                ]),
            ]),
        SplitTemplate(
            name: "PHUL",
            about: "Power Hypertrophy Upper Lower: a heavy and a lighter upper and lower day.",
            cadence: .four,
            days: [
                Day(name: "Upper Power", items: [
                    i("Chest", "Flat Barbell Bench Press", 4, 5),
                    i("Back", "Barbell Row", 4, 5),
                    i("Shoulders", "Overhead Press", 3, 6),
                    i("Back", "Lat Pulldown", 3, 8),
                    i("Biceps", "Barbell Curl", 3, 8),
                ]),
                Day(name: "Lower Power", items: [
                    i("Legs", "Barbell Squat", 4, 5),
                    i("Back", "Deadlift", 3, 5),
                    i("Legs", "Leg Press", 3, 10),
                    i("Legs", "Seated Leg Curl", 3, 8),
                    i("Legs", "Seated Calf Raise", 4, 10),
                ]),
                Day(name: "Upper Hypertrophy", items: [
                    i("Chest", "Incline Dumbbell Bench Press", 4, 10),
                    i("Chest", "Flat Dumbbell Fly", 3, 12),
                    i("Back", "Seated Cable Row", 4, 12),
                    i("Shoulders", "Lateral Dumbbell Raise", 4, 15),
                    i("Biceps", "Seated Incline Dumbbell Curl", 3, 12),
                    i("Triceps", "Rope Push Down", 3, 12),
                ]),
                Day(name: "Lower Hypertrophy", items: [
                    i("Legs", "Barbell Front Squat", 4, 10),
                    i("Legs", "Dumbbell Lunge", 3, 12),
                    i("Legs", "Leg Extension", 3, 15),
                    i("Legs", "Seated Leg Curl", 3, 15),
                    i("Legs", "Seated Calf Raise", 4, 15),
                ]),
            ]),
        SplitTemplate(
            name: "5×5 Strength",
            about: "Two short heavy workouts in turn, five sets of five on the big lifts.",
            cadence: .three,
            days: [
                Day(name: "Strength A", items: [
                    i("Legs", "Barbell Squat", 5, 5),
                    i("Chest", "Flat Barbell Bench Press", 5, 5),
                    i("Back", "Barbell Row", 5, 5),
                ]),
                Day(name: "Strength B", items: [
                    i("Legs", "Barbell Squat", 5, 5),
                    i("Shoulders", "Overhead Press", 5, 5),
                    i("Back", "Deadlift", 1, 5),
                ]),
            ]),
    ]
}

extension Plan {
    /// Copies a template into a new plan. As the current plan, any other plan stops being
    /// current; otherwise it is a draft for the split preview to edit.
    /// Exercises are matched by name in the library and created when missing.
    @discardableResult
    static func make(from template: SplitTemplate, in context: ModelContext, current: Bool = true) -> Plan {
        if current {
            let others = (try? context.fetch(FetchDescriptor<Plan>())) ?? []
            for other in others { other.isCurrent = false }
        }

        let plan = Plan(name: template.name, split: template.name, cadence: template.cadence,
                        isCurrent: current)
        context.insert(plan)
        for (d, day) in template.days.enumerated() {
            let workout = PlanWorkout(name: day.name, order: d)
            context.insert(workout)
            workout.plan = plan
            for (n, item) in day.items.enumerated() {
                let (exercise, variant) = Exercise.planned(item.exercise, category: item.category, in: context)
                let planItem = PlanItem(exercise: exercise, order: n, sets: item.sets, reps: item.reps)
                context.insert(planItem)
                planItem.variant = variant
                planItem.workout = workout
            }
        }
        try? context.save()
        return plan
    }
}

extension Exercise {
    /// A template's exercise: "Leg Extension, Single Leg" is the exercise's own Single leg variant
    /// when there is one and no exercise by the full name.
    static func planned(_ name: String, category: String, in context: ModelContext) -> (Exercise, Variant?) {
        let parts = name.components(separatedBy: ", ")
        if parts.count == 2 {
            let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
            if match(name, in: all) == nil, let base = match(parts[0], in: all),
               let variant = base.variants.first(where: { $0.name.caseInsensitiveCompare(parts[1]) == .orderedSame }) {
                return (base, variant)
            }
        }
        return (named(name, category: category, in: context), nil)
    }

    /// By name (any case), else by one of the library's other names for the same exercise.
    static func match(_ name: String, in all: [Exercise]) -> Exercise? {
        for candidate in ExerciseLibrary.names(for: name) {
            if let found = all.first(where: { $0.name.caseInsensitiveCompare(candidate) == .orderedSame }) {
                return found
            }
        }
        return nil
    }

    /// The library exercise with this name (any case), made in the category if there is none.
    static func named(_ name: String, category: String, in context: ModelContext) -> Exercise {
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        if let found = match(name, in: all) { return found }
        let categories = (try? context.fetch(FetchDescriptor<ExerciseCategory>())) ?? []
        let group = categories.first { $0.name.caseInsensitiveCompare(category) == .orderedSame }
            ?? {
                let made = ExerciseCategory(name: category, sortOrder: categories.count)
                context.insert(made)
                return made
            }()
        let exercise = Exercise(name: name, category: group,
                                kind: ExerciseLibrary.entry(for: name)?.kind ?? .weightReps)
        context.insert(exercise)
        return exercise
    }
}
