import Foundation

/// The gym's kit (Settings > Gym): barbell weight, the plates there are, and the weight steps
/// new exercises start with. An exercise can still get its own step on its edit card.
enum GymSettings {
    enum Equipment { case barbell, dumbbell, machine, other }

    static let barKey = "gym.bar"
    static let platesKey = "gym.plates"
    static let barbellStepKey = "gym.step.barbell"
    static let dumbbellStepKey = "gym.step.dumbbell"
    static let machineStepKey = "gym.step.machine"

    /// Every plate size the plate list offers (kg).
    static let allPlates: [Double] = [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5]
    static let defaultPlates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    private static var d: UserDefaults { .standard }

    static var barKg: Double { d.object(forKey: barKey) as? Double ?? 20 }
    static var barbellStep: Double { d.object(forKey: barbellStepKey) as? Double ?? 2.5 }
    static var dumbbellStep: Double { d.object(forKey: dumbbellStepKey) as? Double ?? 2 }
    static var machineStep: Double { d.object(forKey: machineStepKey) as? Double ?? 5 }

    static var plates: [Double] {
        get {
            guard let text = d.string(forKey: platesKey) else { return defaultPlates }
            return text.split(separator: ",").compactMap { Double($0) }.sorted(by: >)
        }
        set { d.set(newValue.sorted(by: >).map { String($0) }.joined(separator: ","), forKey: platesKey) }
    }

    /// What kit an exercise uses, from its name.
    static func equipment(for name: String) -> Equipment {
        let n = name.lowercased()
        if n.contains("dumbbell") || n.contains("kettlebell") { return .dumbbell }
        if n.contains("barbell") || n.contains("deadlift") || n.contains("squat") && !n.contains("machine")
            || n.contains("ez-bar") || n.contains("ez bar") || n.contains("overhead press") { return .barbell }
        if n.contains("cable") || n.contains("machine") || n.contains("pulldown") || n.contains("leg press")
            || n.contains("leg extension") || n.contains("leg curl") || n.contains("pec deck")
            || n.contains("push down") || n.contains("pushdown") || n.contains("smith") { return .machine }
        return .other
    }

    static func step(for name: String) -> Double {
        switch equipment(for: name) {
        case .barbell, .other: barbellStep
        case .dumbbell: dumbbellStep
        case .machine: machineStep
        }
    }
}

/// Plates per side for a barbell weight.
struct PlateLoad: Equatable {
    let bar: Double
    /// Heaviest first, for one side.
    let perSide: [Double]
    /// What the bar and plates add up to (may be under the target if the plates can't make it).
    let total: Double

    /// Greedy from the heaviest plate; with a set of standard plates it finds the exact load
    /// whenever one exists.
    static func make(target: Double, bar: Double = GymSettings.barKg,
                     plates: [Double] = GymSettings.plates) -> PlateLoad {
        var left = max(0, (target - bar) / 2)
        var side: [Double] = []
        for plate in plates.sorted(by: >) where plate > 0 {
            while left + 0.0001 >= plate {
                side.append(plate)
                left -= plate
            }
        }
        let total = bar + 2 * side.reduce(0, +)
        return PlateLoad(bar: bar, perSide: side, total: total)
    }
}

/// Warm-up sets before a working weight.
enum WarmUp {
    /// Barbell: the empty bar for 10, then 50 % × 5, 70 % × 3 and 85 % × 2 of the working weight
    /// (each rounded down to the step, skipped when not above the one before).
    /// Other kit: 50 % × 8 and 75 % × 4.
    static func sets(working: Double, equipment: GymSettings.Equipment, step: Double,
                     bar: Double = GymSettings.barKg) -> [(weightKg: Double, reps: Int)] {
        guard working > 0 else { return [] }
        let round: (Double) -> Double = { step > 0 ? ($0 / step).rounded(.down) * step : $0 }
        var result: [(weightKg: Double, reps: Int)] = []
        let ramp: [(Double, Int)]
        if equipment == .barbell {
            guard working > bar else { return [] }
            result.append((bar, 10))
            ramp = [(0.5, 5), (0.7, 3), (0.85, 2)]
        } else {
            ramp = [(0.5, 8), (0.75, 4)]
        }
        for (share, reps) in ramp {
            let kg = round(working * share)
            if kg > (result.last?.weightKg ?? 0), kg < working { result.append((kg, reps)) }
        }
        return result
    }
}
