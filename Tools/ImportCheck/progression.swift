// Checks for Progression.suggest. Run together with main.swift (see README).
import Foundation

func checkProgression(_ expect: (Bool, String) -> Void) {
    let up = Progression.suggest(last: [(80, 8), (80, 8), (80, 8)], step: 2.5, usesWeight: true)
    expect(up?.weightKg == 82.5 && up?.reps == 8 && up?.isIncrease == true, "all reps hit → +2.5 kg")

    let stay = Progression.suggest(last: [(80, 8), (80, 8), (80, 6)], step: 2.5, usesWeight: true)
    expect(stay?.weightKg == 80 && stay?.reps == 8 && stay?.isIncrease == false, "missed reps → same weight")

    let warmup = Progression.suggest(last: [(40, 10), (80, 6), (80, 6)], step: 5, usesWeight: true)
    expect(warmup?.weightKg == 85 && warmup?.reps == 6, "lighter sets ignored, top weight used")

    let reps = Progression.suggest(last: [(0, 12), (0, 15)], step: 2.5, usesWeight: false)
    expect(reps?.reps == 16 && reps?.weightKg == 0, "reps only → best + 1")

    expect(Progression.suggest(last: [], step: 2.5, usesWeight: true) == nil, "no history → no suggestion")
    print("progression:", up!.reason, "|", stay!.reason)
}
