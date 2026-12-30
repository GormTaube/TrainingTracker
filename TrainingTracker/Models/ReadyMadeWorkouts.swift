import Foundation
import SwiftData

/// A single workout ready to use (Gorm, 30 Dec): start it as it is, or add it to a plan and
/// change it there. Exercise names are the library's own; missing ones are created on use.
struct ReadyMadeWorkout: Identifiable {
    struct Section: Identifiable {
        let name: String
        let workouts: [ReadyMadeWorkout]
        var id: String { name }
    }

    let name: String
    let items: [SplitTemplate.Item]

    var id: String { name }
    var setCount: Int { items.reduce(0) { $0 + $1.sets } }
}

private func i(_ category: String, _ exercise: String, _ sets: Int, _ reps: Int) -> SplitTemplate.Item {
    SplitTemplate.Item(category: category, exercise: exercise, sets: sets, reps: reps)
}

extension ReadyMadeWorkout {
    static let sections: [Section] = [fullBody, upperLower, pushPullLegs, muscles, heavy, bodyweight]

    private static let fullBody = Section(name: "Full body", workouts: [
        ReadyMadeWorkout(name: "Full body, barbell", items: [
            i("Legs", "Squat (Barbell)", 3, 8),
            i("Chest", "Bench Press (Barbell)", 3, 8),
            i("Back", "Bent-Over Row (Barbell)", 3, 8),
            i("Shoulders", "Overhead Press (Barbell)", 2, 10),
            i("Biceps", "Curl (Barbell)", 2, 10),
        ]),
        ReadyMadeWorkout(name: "Full body, dumbbells", items: [
            i("Legs", "Goblet Squat (Dumbbell)", 3, 10),
            i("Chest", "Bench Press (Dumbbell)", 3, 10),
            i("Back", "Bent-Over Row (Dumbbell)", 3, 10),
            i("Legs", "Romanian Deadlift (Dumbbell)", 3, 10),
            i("Shoulders", "Seated Shoulder Press (Dumbbell)", 2, 12),
            i("Biceps", "Curl (Dumbbell)", 2, 12),
        ]),
        ReadyMadeWorkout(name: "Full body, machines", items: [
            i("Legs", "Leg Press (Machine)", 3, 12),
            i("Chest", "Chest Press (Machine)", 3, 12),
            i("Back", "Seated Row (Machine)", 3, 12),
            i("Legs", "Seated Leg Curl (Machine)", 2, 12),
            i("Shoulders", "Shoulder Press (Machine)", 2, 12),
            i("Abs", "Crunch (Machine)", 2, 15),
        ]),
        ReadyMadeWorkout(name: "Short full body", items: [
            i("Legs", "Goblet Squat (Dumbbell)", 3, 12),
            i("Chest", "Push-Up", 3, 12),
            i("Back", "Lat Pulldown (Cable)", 3, 12),
        ]),
    ])

    private static let upperLower = Section(name: "Upper and lower body", workouts: [
        ReadyMadeWorkout(name: "Upper body", items: [
            i("Chest", "Bench Press (Barbell)", 4, 8),
            i("Back", "Bent-Over Row (Barbell)", 4, 8),
            i("Shoulders", "Seated Shoulder Press (Dumbbell)", 3, 10),
            i("Back", "Lat Pulldown (Cable)", 3, 10),
            i("Biceps", "Curl (Dumbbell)", 2, 12),
            i("Triceps", "Triceps Pushdown (Cable)", 2, 12),
        ]),
        ReadyMadeWorkout(name: "Upper body, dumbbells", items: [
            i("Chest", "Incline Bench Press (Dumbbell)", 3, 10),
            i("Back", "Bent-Over Row (Dumbbell)", 3, 10),
            i("Shoulders", "Seated Shoulder Press (Dumbbell)", 3, 10),
            i("Shoulders", "Lateral Raise (Dumbbell)", 3, 15),
            i("Biceps", "Hammer Curl (Dumbbell)", 3, 12),
            i("Triceps", "Overhead Triceps Extension (Dumbbell)", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Lower body", items: [
            i("Legs", "Squat (Barbell)", 4, 8),
            i("Legs", "Romanian Deadlift (Barbell)", 3, 10),
            i("Legs", "Leg Press (Machine)", 3, 12),
            i("Legs", "Seated Leg Curl (Machine)", 3, 12),
            i("Legs", "Standing Calf Raise (Machine)", 4, 15),
        ]),
        ReadyMadeWorkout(name: "Lower body, machines", items: [
            i("Legs", "Leg Press (Machine)", 4, 10),
            i("Legs", "Leg Extension (Machine)", 3, 12),
            i("Legs", "Lying Leg Curl (Machine)", 3, 12),
            i("Legs", "Hip Abduction (Machine)", 3, 15),
            i("Legs", "Seated Calf Raise (Machine)", 4, 15),
        ]),
        ReadyMadeWorkout(name: "Glutes and hamstrings", items: [
            i("Legs", "Hip Thrust (Barbell)", 4, 10),
            i("Legs", "Romanian Deadlift (Barbell)", 3, 10),
            i("Legs", "Bulgarian Split Squat (Dumbbell)", 3, 10),
            i("Legs", "Seated Leg Curl (Machine)", 3, 12),
            i("Legs", "Glute Kickback (Cable)", 3, 15),
        ]),
    ])

    private static let pushPullLegs = Section(name: "Push, pull and legs", workouts: [
        ReadyMadeWorkout(name: "Push day", items: [
            i("Chest", "Bench Press (Barbell)", 4, 8),
            i("Chest", "Incline Bench Press (Dumbbell)", 3, 10),
            i("Shoulders", "Seated Shoulder Press (Dumbbell)", 3, 10),
            i("Shoulders", "Lateral Raise (Dumbbell)", 3, 15),
            i("Triceps", "Triceps Pushdown (Cable)", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Pull day", items: [
            i("Back", "Pull-Up", 3, 6),
            i("Back", "Bent-Over Row (Barbell)", 3, 8),
            i("Back", "Seated Row (Cable)", 3, 10),
            i("Shoulders", "Face Pull (Cable)", 3, 15),
            i("Biceps", "Curl (Barbell)", 3, 10),
        ]),
        ReadyMadeWorkout(name: "Leg day", items: [
            i("Legs", "Squat (Barbell)", 4, 8),
            i("Legs", "Romanian Deadlift (Barbell)", 3, 10),
            i("Legs", "Leg Extension (Machine)", 3, 12),
            i("Legs", "Seated Leg Curl (Machine)", 3, 12),
            i("Legs", "Standing Calf Raise (Machine)", 4, 15),
        ]),
    ])

    private static let muscles = Section(name: "Muscle groups", workouts: [
        ReadyMadeWorkout(name: "Chest and back", items: [
            i("Chest", "Bench Press (Barbell)", 4, 8),
            i("Back", "Lat Pulldown (Cable)", 4, 10),
            i("Chest", "Incline Bench Press (Dumbbell)", 3, 10),
            i("Back", "Seated Row (Cable)", 3, 10),
            i("Chest", "Fly (Cable)", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Chest and triceps", items: [
            i("Chest", "Bench Press (Barbell)", 4, 8),
            i("Chest", "Incline Bench Press (Dumbbell)", 3, 10),
            i("Chest", "Fly (Machine)", 3, 12),
            i("Triceps", "Lying Triceps Extension (EZ Bar)", 3, 10),
            i("Triceps", "Triceps Pushdown (Cable)", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Back and biceps", items: [
            i("Back", "Lat Pulldown (Cable)", 4, 10),
            i("Back", "Bent-Over Row (Barbell)", 3, 8),
            i("Back", "Straight-Arm Pulldown (Cable)", 3, 12),
            i("Biceps", "Curl (EZ Bar)", 3, 10),
            i("Biceps", "Hammer Curl (Dumbbell)", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Shoulders", items: [
            i("Shoulders", "Overhead Press (Barbell)", 4, 8),
            i("Shoulders", "Lateral Raise (Dumbbell)", 4, 15),
            i("Shoulders", "Rear Delt Fly (Machine)", 3, 15),
            i("Shoulders", "Shrug (Dumbbell)", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Arms", items: [
            i("Triceps", "Close-Grip Bench Press (Barbell)", 3, 8),
            i("Biceps", "Curl (Barbell)", 3, 10),
            i("Triceps", "Overhead Triceps Extension (Cable)", 3, 12),
            i("Biceps", "Incline Curl (Dumbbell)", 3, 12),
            i("Underarms", "Reverse Curl (EZ Bar)", 2, 15),
        ]),
        ReadyMadeWorkout(name: "Abs", items: [
            i("Abs", "Hanging Knee Raise", 3, 12),
            i("Abs", "Kneeling Crunch (Cable)", 3, 15),
            i("Abs", "Russian Twist", 3, 20),
            i("Abs", "Ab Wheel Rollout", 3, 8),
        ]),
    ])

    private static let heavy = Section(name: "Heavy, few reps", workouts: [
        ReadyMadeWorkout(name: "Heavy squat", items: [
            i("Legs", "Squat (Barbell)", 5, 5),
            i("Legs", "Leg Press (Machine)", 3, 8),
            i("Legs", "Seated Leg Curl (Machine)", 3, 10),
            i("Abs", "Kneeling Crunch (Cable)", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Heavy bench press", items: [
            i("Chest", "Bench Press (Barbell)", 5, 5),
            i("Triceps", "Close-Grip Bench Press (Barbell)", 3, 8),
            i("Back", "Bent-Over Row (Barbell)", 4, 8),
            i("Shoulders", "Lateral Raise (Dumbbell)", 3, 15),
        ]),
        ReadyMadeWorkout(name: "Heavy deadlift", items: [
            i("Back", "Deadlift (Barbell)", 5, 3),
            i("Legs", "Front Squat (Barbell)", 3, 6),
            i("Back", "Lat Pulldown (Cable)", 3, 10),
            i("Back", "Back Extension", 3, 12),
        ]),
    ])

    private static let bodyweight = Section(name: "Bodyweight", workouts: [
        ReadyMadeWorkout(name: "Pull-up bar", items: [
            i("Back", "Pull-Up", 4, 6),
            i("Chest", "Push-Up", 4, 12),
            i("Back", "Chin-Up", 3, 6),
            i("Abs", "Hanging Knee Raise", 3, 12),
        ]),
        ReadyMadeWorkout(name: "Push-ups and abs", items: [
            i("Chest", "Push-Up", 4, 12),
            i("Triceps", "Bench Dip", 3, 12),
            i("Abs", "Lying Leg Raise", 3, 12),
            i("Abs", "Russian Twist", 3, 20),
        ]),
    ])

    /// Copies it into a workout of its own. In a plan it goes last, under a name no other workout
    /// there has: the plan finds its workouts by name.
    @discardableResult
    func make(in context: ModelContext, for plan: Plan? = nil) -> PlanWorkout {
        let others: [PlanWorkout] = plan?.workouts ?? []
        let taken: [String] = others.map { $0.name }
        var title = name
        var number = 2
        while taken.contains(title) {
            title = "\(name) \(number)"
            number += 1
        }
        let last: Int = others.map { $0.order }.max() ?? -1
        let workout = PlanWorkout(name: title, order: last + 1)
        context.insert(workout)
        for (index, item) in items.enumerated() {
            let (exercise, variant) = Exercise.planned(item.exercise, category: item.category, in: context)
            let planItem = PlanItem(exercise: exercise, order: index, sets: item.sets, reps: item.reps)
            context.insert(planItem)
            planItem.variant = variant
            planItem.workout = workout
        }
        workout.plan = plan
        return workout
    }
}

extension Workout {
    /// Fills a workout just started with a ready-made one; the copy it goes through isn't kept.
    func fill(from ready: ReadyMadeWorkout, in context: ModelContext) {
        let copy = ready.make(in: context)
        fill(from: copy, in: context)
        context.delete(copy)
    }
}
