import Foundation
import SwiftData

/// "Dummy data" in Settings (Gorm, 30 Dec): twelve weeks of made-up training to look around in.
///
/// It lives in a database of its own, so real training is never mixed with it: switched on, the
/// app opens that database; switched off, it opens the real one again, just as it was. Settings
/// changed in between (gyms, maxes, rest) go back too, and nothing is sent to Apple Health.
@MainActor
enum DemoData {
    nonisolated static let key = "demoData"
    /// Each time it is switched on gets a fresh file: demo-1.store, demo-2.store, …
    private static let runKey = "demoDataRun"
    private static let savedKey = "demoDataSaved"

    nonisolated static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    // MARK: The two databases

    static let schema = Schema([
        ExerciseCategory.self, Exercise.self, Variant.self, Workout.self, SetEntry.self,
        WorkoutExercise.self, BodyMeasurement.self, Plan.self, PlanWorkout.self, PlanItem.self,
        Photo.self, MachineSetting.self, ExerciseNote.self,
    ])

    /// The real one, where it has always been.
    private static let own: ModelContainer = {
        do {
            return try ModelContainer(for: schema)
        } catch {
            fatalError("The training database couldn't be opened: \(error)")
        }
    }()

    private static var demo: (run: Int, container: ModelContainer)?

    static func container(demo on: Bool) -> ModelContainer {
        guard on else { return own }
        let run = UserDefaults.standard.integer(forKey: runKey)
        if let demo, demo.run == run { return demo.container }
        if let opened = open(run) {
            demo = (run, opened)
            return opened
        }
        return own
    }

    private static func open(_ run: Int) -> ModelContainer? {
        let url = URL.applicationSupportDirectory.appending(path: "demo-\(run).store")
        return try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
    }

    // MARK: On and off

    /// False when it couldn't be made; then nothing has changed.
    static func turnOn() -> Bool {
        guard !isOn else { return true }
        let d = UserDefaults.standard
        let before = settings()
        demo = nil
        deleteFiles()
        let run = d.integer(forKey: runKey) + 1
        d.set(run, forKey: runKey)
        guard let made = open(run) else { return false }
        d.set(before, forKey: savedKey)
        StartingWeights.save(bench: 80, squat: 110, deadlift: 130)
        if LifterProfile.sex == nil { d.set(StrengthStandards.Sex.male.rawValue, forKey: LifterProfile.sexKey) }
        if LifterProfile.age == nil {
            d.set(Calendar.current.component(.year, from: .now) - 38, forKey: LifterProfile.birthYearKey)
        }
        do {
            try fill(made.mainContext)
        } catch {
            restoreSettings()
            return false
        }
        demo = (run, made)
        d.set(true, forKey: key)
        return true
    }

    static func turnOff() {
        guard isOn else { return }
        restoreSettings()
        UserDefaults.standard.set(false, forKey: key)
        // The file goes the next time the app starts or dummy data is switched on; the page that
        // is closing may still be reading it.
        demo = nil
    }

    /// At launch: removes what an earlier round left behind.
    static func cleanUp() {
        if !isOn { deleteFiles() }
    }

    private static func deleteFiles() {
        let folder = URL.applicationSupportDirectory
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix("demo-") || name.hasPrefix(".demo-") {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    // MARK: Settings kept apart

    private static func settings() -> [String: Any] {
        guard let id = Bundle.main.bundleIdentifier else { return [:] }
        return (UserDefaults.standard.persistentDomain(forName: id) ?? [:]).filter { !$0.key.hasPrefix(key) }
    }

    private static func restoreSettings() {
        let d = UserDefaults.standard
        guard let saved = d.dictionary(forKey: savedKey) else { return }
        for name in settings().keys where saved[name] == nil { d.removeObject(forKey: name) }
        for (name, value) in saved { d.set(value, forKey: name) }
        d.removeObject(forKey: savedKey)
    }

    // MARK: The made-up training

    /// Four days a week for twelve weeks up to yesterday, on the Upper / Lower plan, with weights
    /// that slowly go up, and a body weight every week.
    static func fill(_ context: ModelContext, now: Date = .now) throws {
        _ = ExerciseLibrary.addMissing(in: context)
        guard let template = SplitTemplate.all.first(where: { $0.name == "Upper / Lower" }) else {
            throw CocoaError(.coderInvalidValue)
        }
        let plan = Plan.make(from: template, in: context)

        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let today = calendar.startOfDay(for: now)
        let trainingDays: Set<Int> = [2, 3, 5, 6]  // Mon, Tue, Thu, Fri
        let length = 84
        guard let first = calendar.date(byAdding: .day, value: -length, to: today) else { return }
        plan.createdAt = first
        plan.startsAt = first

        // Where each exercise ends up today, worked out before anything is logged.
        var goal: [PersistentIdentifier: Double] = [:]
        for item in plan.workouts.flatMap(\.items) {
            guard let exercise = item.exercise, exercise.kind.usesWeight else { continue }
            let kg = StartingWeights.weight(for: exercise, variant: item.variant, reps: item.reps)
            // The light first-day weights grow to what a trained lifter uses.
            goal[item.persistentModelID] = kg == StartingWeights.light(for: exercise.name) ? kg * 3 : kg
        }

        let days = plan.orderedWorkouts
        guard !days.isEmpty else { throw CocoaError(.coderInvalidValue) }
        var turn = 0
        for offset in 0..<length {
            guard let day = calendar.date(byAdding: .day, value: offset, to: first),
                  trainingDays.contains(calendar.component(.weekday, from: day)),
                  offset % 19 != 11 else { continue }  // a missed day now and then
            let planned = days[turn % days.count]
            let start = day.addingTimeInterval(Double(17 * 3600 + (turn * 7 % 50) * 60))
            log(planned, start: start, share: Double(offset) / Double(length), turn: turn, goal: goal, in: context)
            turn += 1
        }
        plan.nextIndex = turn % days.count

        for week in 0...12 {
            guard let day = calendar.date(byAdding: .day, value: week * 7 - 1, to: first) else { continue }
            let wobble: [Double] = [0, 0.3, -0.2, 0.1]
            let kg: Double = 84 - Double(week) * 0.25 + wobble[week % 4]
            context.insert(BodyMeasurement(date: day.addingTimeInterval(8 * 3600), kind: "Weight",
                                           value: (kg * 10).rounded() / 10, unit: "kg"))
        }
        context.insert(BodyMeasurement(date: first.addingTimeInterval(8 * 3600), kind: "Height", value: 182, unit: "cm"))
        try context.save()
    }

    private static func log(_ planned: PlanWorkout, start: Date, share: Double, turn: Int,
                            goal: [PersistentIdentifier: Double], in context: ModelContext) {
        let workout = Workout(date: start, startedAt: start, finishedAt: start)
        workout.planWorkoutName = planned.name
        if turn % 9 == 4 { workout.notes = "Felt strong today." }
        if turn % 9 == 8 { workout.notes = "Slept badly, kept it short." }
        context.insert(workout)

        var clock = start.addingTimeInterval(5 * 60)
        var order = 0
        func add(_ exercise: Exercise, _ variant: Variant?, _ kg: Double, _ reps: Int, warmUp: Bool = false) {
            let set = SetEntry(workout: workout, exercise: exercise, variant: variant, order: order,
                               weightKg: kg, reps: reps, isWarmup: warmUp, isDone: true)
            set.completedAt = clock
            context.insert(set)
            order += 1
            clock = clock.addingTimeInterval(warmUp ? 100 : 150)
        }

        for (place, item) in planned.orderedItems.enumerated() {
            guard let exercise = item.exercise, exercise.kind.usesReps else { continue }
            let end = goal[item.persistentModelID] ?? 0
            let step = max(exercise.step, 0.5)
            // From about 80 % of today's weight, in the exercise's own steps.
            let grown: Double = 0.8 + 0.2 * share
            let steps: Double = (end * grown / step).rounded()
            let kg: Double = end > 0 ? max(step, steps * step) : 0
            if place == 0, kg >= 40 {
                add(exercise, item.variant, (kg * 0.5 / step).rounded() * step, 8, warmUp: true)
            }
            for number in 0..<max(item.sets, 1) {
                // The last set drops a rep or two on some days.
                let tired = number == item.sets - 1 ? [0, 1, 0, 2][turn % 4] : 0
                add(exercise, item.variant, kg, max(1, item.reps - tired))
            }
        }
        workout.finishedAt = clock.addingTimeInterval(3 * 60)
    }
}
