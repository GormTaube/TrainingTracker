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
    /// Collars on the bar: -1 = none, 0 = spring clips (no weight), 2.5 = competition collars.
    static let collarKey = "gym.collar"

    /// Every plate size the plate list offers (kg).
    static let allPlates: [Double] = [25, 20, 15, 10, 5, 2.5, 2, 1.25, 1, 0.5]
    static let defaultPlates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]

    private static var d: UserDefaults { .standard }

    // The default setup (Settings > Gym), used when no gym is picked.
    static var defaultBarKg: Double { d.object(forKey: barKey) as? Double ?? 20 }
    static var defaultCollar: Double { d.object(forKey: collarKey) as? Double ?? 0 }
    static var defaultBarbellStep: Double { d.object(forKey: barbellStepKey) as? Double ?? 2.5 }
    static var defaultDumbbellStep: Double { d.object(forKey: dumbbellStepKey) as? Double ?? 2 }
    static var defaultMachineStep: Double { d.object(forKey: machineStepKey) as? Double ?? 5 }
    static var defaultPlatesSetting: [Double] {
        guard let text = d.string(forKey: platesKey) else { return defaultPlates }
        return text.split(separator: ",").compactMap { Double($0) }.sorted(by: >)
    }

    // What the app uses: the current gym's kit when one is picked, else the default setup.
    static var barKg: Double { GymStore.current?.barKg ?? defaultBarKg }

    /// Weight of one collar, or nil when no collars are used. Default: clips (drawn, no weight).
    static var collarKg: Double? {
        let value = GymStore.current?.collar ?? defaultCollar
        return value < 0 ? nil : value
    }

    /// The bar an exercise is loaded on (Gorm, 21 Dec: tap the bar weight in the logger to
    /// swap it, e.g. to a 15 kg bar); the gym's barbell unless changed.
    static func barKg(for exercise: String) -> Double {
        d.object(forKey: "gym.bar.exercise." + exercise) as? Double ?? barKg
    }

    static func setBarKg(_ kg: Double, for exercise: String) {
        d.set(kg, forKey: "gym.bar.exercise." + exercise)
    }

    /// The bars the logger's bar weight cycles through.
    static var barOptions: [Double] {
        var options: [Double] = [barKg]
        for kg in [20.0, 15, 10] where !options.contains(kg) { options.append(kg) }
        return options
    }
    static var barbellStep: Double { GymStore.current?.barbellStep ?? defaultBarbellStep }
    static var dumbbellStep: Double { GymStore.current?.dumbbellStep ?? defaultDumbbellStep }
    static var machineStep: Double { GymStore.current?.machineStep ?? defaultMachineStep }

    /// The current gym's plates (changing them changes that gym), else the default setup's.
    static var plates: [Double] {
        get { GymStore.current?.plates.sorted(by: >) ?? defaultPlatesSetting }
        set {
            if GymStore.current != nil {
                GymStore.updateCurrent { $0.plates = newValue.sorted(by: >) }
            } else {
                setDefaultPlates(newValue)
            }
        }
    }

    static func setDefaultPlates(_ plates: [Double]) {
        d.set(plates.sorted(by: >).map { String($0) }.joined(separator: ","), forKey: platesKey)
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

    /// Exact pounds to kilograms.
    static let kgPerLb = 0.45359237
    private static func lbKey(_ name: String) -> String { "unit.lb.\(name)" }

    /// Does this exercise read in pounds? Set by hand for the exercise (at the current gym, or
    /// without a gym), else the current gym's machine unit for machines and cables. Weights are
    /// always saved in kg; lb is only how the logger shows and steps them.
    static func usesLb(for name: String) -> Bool {
        if let gym = GymStore.current {
            if let own = gym.exercises[name]?.lb { return own }
            return (gym.machineLb ?? false) && equipment(for: name) == .machine
        }
        return d.bool(forKey: lbKey(name))
    }

    static func setLb(_ lb: Bool, for name: String) {
        guard var gym = GymStore.current else {
            d.set(lb, forKey: lbKey(name)); return
        }
        var entry = gym.exercises[name] ?? GymExercise()
        let byGym = (gym.machineLb ?? false) && equipment(for: name) == .machine
        entry.lb = lb == byGym ? nil : lb
        gym.exercises[name] = entry.isEmpty ? nil : entry
        GymStore.save(gym)
    }

    /// The − / + step in lb for an exercise that reads in pounds.
    static var lbStep: Double { GymStore.current?.lbStep ?? 5 }

    static func step(for name: String) -> Double {
        // A step set for this exercise at the current gym comes first.
        if let own = GymStore.current?.exercises[name]?.step { return own }
        return switch equipment(for: name) {
        case .barbell, .other: barbellStep
        case .dumbbell: dumbbellStep
        case .machine: machineStep
        }
    }
}

/// Plates per side for a barbell weight.
struct PlateLoad: Equatable {
    let bar: Double
    /// One collar's weight, or nil without collars.
    var collar: Double? = nil
    /// Heaviest first, for one side.
    let perSide: [Double]
    /// What the bar and plates add up to (may be under the target if the plates can't make it).
    let total: Double

    /// Greedy from the heaviest plate; with a set of standard plates it finds the exact load
    /// whenever one exists.
    static func make(target: Double, bar: Double = GymSettings.barKg,
                     collar: Double? = GymSettings.collarKg,
                     plates: [Double] = GymSettings.plates) -> PlateLoad {
        let fixed = bar + 2 * (collar ?? 0)
        var left = max(0, (target - fixed) / 2)
        var side: [Double] = []
        for plate in plates.sorted(by: >) where plate > 0 {
            while left + 0.0001 >= plate {
                side.append(plate)
                left -= plate
            }
        }
        let total = fixed + 2 * side.reduce(0, +)
        return PlateLoad(bar: bar, collar: collar, perSide: side, total: total)
    }

    /// The bar with its collars: the lightest this load can be.
    var empty: Double { bar + 2 * (collar ?? 0) }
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
