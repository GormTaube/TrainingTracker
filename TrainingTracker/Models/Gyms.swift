import Foundation
import CoreLocation

/// Gyms (Gorm, 27 Dec): optional. Each gym keeps its own kit (bar, plates, collars, weight
/// steps), which exercises aren't there and, per exercise, its own step (machines differ).
/// With no gyms the app works as before on the single setup in Settings > Gym.
/// Kept as JSON in UserDefaults so the static GymSettings can read the current gym anywhere.
struct Gym: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var barKg: Double = 20
    var plates: [Double] = GymSettings.defaultPlates
    /// How many of each plate, as GymSettings.plateCounts writes it (nil = no limits).
    var plateCounts: String?
    /// -1 = none, 0 = clips (drawn, no weight), 2.5 = competition collars.
    var collar: Double = 0
    var barbellStep: Double = 2.5
    var dumbbellStep: Double = 2
    var machineStep: Double = 5
    /// Gorm (27 Dec): some gyms' machines are in pounds. true = machines and cables read in lb
    /// here (weights are still saved in kg). nil/false = kg.
    var machineLb: Bool?
    /// The − / + step on lb machines, in lb (nil = 5 lb).
    var lbStep: Double?
    /// Where the gym is, for picking it automatically (set from the gym's page).
    var latitude: Double?
    var longitude: Double?
    /// What the gym has (Gorm, 27 Dec: tick the equipment, the app works out the exercises).
    /// nil = a full gym, everything there.
    var equipment: Set<GymEquipment>?
    /// Per exercise name: a manual yes/no that overrides the equipment, or its own step here.
    var exercises: [String: GymExercise] = [:]

    var location: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }

    func has(_ item: GymEquipment) -> Bool { equipment?.contains(item) ?? true }

    /// What the exercise needs that the gym doesn't have (empty when it can be done here).
    func lacks(for exercise: String) -> [GymEquipment] {
        GymEquipment.needs(exercise).compactMap { options in
            options.contains(where: has) ? nil : options.first
        }
    }

    /// Not doable here: by its equipment, unless set by hand for this gym.
    func isMissing(_ exercise: String) -> Bool {
        if let available = exercises[exercise]?.available { return !available }
        return !lacks(for: exercise).isEmpty
    }

    /// A new gym starts from the current default setup.
    static func new(named name: String) -> Gym {
        Gym(name: name, barKg: GymSettings.defaultBarKg, plates: GymSettings.defaultPlatesSetting,
            plateCounts: GymSettings.text(from: GymSettings.defaultPlateCounts),
            collar: GymSettings.defaultCollar, barbellStep: GymSettings.defaultBarbellStep,
            dumbbellStep: GymSettings.defaultDumbbellStep, machineStep: GymSettings.defaultMachineStep)
    }
}

struct GymExercise: Codable, Hashable {
    /// Set by hand: true = can be done here, false = can't. nil = by the gym's equipment.
    var available: Bool?
    var step: Double?
    /// Set by hand: this exercise reads in lb (true) or kg (false) here. nil = the gym's machine unit.
    var lb: Bool?

    var isEmpty: Bool { available == nil && step == nil && lb == nil }
}

/// Equipment a gym can have: the master list of a well-equipped gym (Gorm, 27 Dec), in four
/// groups. Exercises need it by name (`needs`), so ticking what a gym has is enough to know
/// what can be done there.
enum GymEquipment: String, Codable, CaseIterable, Identifiable {
    // Free weights
    case barbell, ezBar, trapBar, dumbbells, kettlebells
    // Racks and benches
    case rack, bench, adjustableBench, preacherBench, backExtension, landmine
    // Cables and machines
    case cable, latPulldown, seatedRow, legPress, hackSquat, legExtension, legCurl, calfRaise,
         chestPress, shoulderPress, pecDeck, smith
    // Bodyweight and extras
    case pullUpBar, dipBars, rings, box, bands, abWheel

    var id: String { rawValue }

    enum Group: String, CaseIterable, Identifiable {
        case free = "Free weights"
        case racks = "Racks and benches"
        case machines = "Cables and machines"
        case extras = "Bodyweight and extras"
        var id: String { rawValue }
        var items: [GymEquipment] { GymEquipment.allCases.filter { $0.group == self } }
    }

    var group: Group {
        switch self {
        case .barbell, .ezBar, .trapBar, .dumbbells, .kettlebells: .free
        case .rack, .bench, .adjustableBench, .preacherBench, .backExtension, .landmine: .racks
        case .pullUpBar, .dipBars, .rings, .box, .bands, .abWheel: .extras
        default: .machines
        }
    }

    var title: String {
        switch self {
        case .barbell: "Barbell and plates"
        case .ezBar: "EZ bar"
        case .trapBar: "Trap bar"
        case .dumbbells: "Dumbbells"
        case .kettlebells: "Kettlebells"
        case .rack: "Squat rack"
        case .bench: "Flat bench"
        case .adjustableBench: "Adjustable bench"
        case .preacherBench: "Preacher bench"
        case .backExtension: "Back extension / GHD"
        case .landmine: "Landmine"
        case .cable: "Cable station"
        case .latPulldown: "Lat pulldown"
        case .seatedRow: "Seated row"
        case .legPress: "Leg press"
        case .hackSquat: "Hack squat"
        case .legExtension: "Leg extension"
        case .legCurl: "Leg curl"
        case .calfRaise: "Calf raise machine"
        case .chestPress: "Chest press machine"
        case .shoulderPress: "Shoulder press machine"
        case .pecDeck: "Pec deck"
        case .smith: "Smith machine"
        case .pullUpBar: "Pull-up bar"
        case .dipBars: "Dip bars"
        case .rings: "Rings / TRX"
        case .box: "Plyo box"
        case .bands: "Bands"
        case .abWheel: "Ab wheel"
        }
    }

    /// A home gym to start from: dumbbells, an adjustable bench, a pull-up bar and bands.
    static let home: Set<GymEquipment> = [.dumbbells, .adjustableBench, .pullUpBar, .bands]

    /// What an exercise needs, from its name: each inner list is one need, met by any of its
    /// items (a pulldown works on a lat pulldown or a cable station). Empty = bodyweight.
    static func needs(_ name: String) -> [[GymEquipment]] {
        let n = " " + name.lowercased() + " "
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }
        var result: [[GymEquipment]] = []
        func need(_ items: GymEquipment...) { if !result.contains(items) { result.append(items) } }

        if has("smith") { return [[.smith]] }
        // Cardio machines aren't on the list.
        if has("rowing machine") { return [] }
        // Machines and cables
        if has("pulldown", "pull down") && !has("straight") { need(.latPulldown, .cable) }
        else if has("seated row", "seated cable row", "machine row") { need(.seatedRow, .cable) }
        else if has("cable", "push down", "pushdown", "face pull", "crossover") { need(.cable) }
        if has("leg press") { need(.legPress) }
        if has("hack squat") { need(.hackSquat) }
        if has("leg extension") { need(.legExtension) }
        if has("leg curl") && !has("nordic") { need(.legCurl) }
        if has("seated calf", "calf raise machine", "machine calf", "calf raise (machine") { need(.calfRaise) }
        if has("pec deck", "machine fly", "machine flies", "fly (machine") { need(.pecDeck, .cable) }
        if has("machine") && result.isEmpty {
            if has("chest", "bench") { need(.chestPress) }
            else if has("shoulder", "overhead") { need(.shoulderPress) }
            else { need(.chestPress, .shoulderPress, .pecDeck, .seatedRow, .legPress) }
        }
        let machine = !result.isEmpty
        // Bodyweight and extras
        if has("pull up", "pull-up", "pullup", "chin up", "chin-up", "chinup", "hanging", "toes to bar") { need(.pullUpBar) }
        if has("bench dip") { need(.bench, .adjustableBench, .box) }
        else if has(" dip ", " dips ", "dip,") { need(.dipBars) }
        if has(" ring", "trx") { need(.rings) }
        if has("box jump", "box squat") { need(.box) }
        if has("step up", "step-up") { need(.box, .bench, .adjustableBench) }
        if has(" band") { need(.bands) }
        if has("ab wheel", "rollout", "roll-out") { need(.abWheel) }
        // Free weights
        if has("kettlebell") { need(.kettlebells) }
        if has("dumbbell") { need(.dumbbells) }
        if has("trap bar", "hex bar") { need(.trapBar) }
        else if has("ez bar", "ez-bar", "ez curl") { need(.ezBar, .barbell) }
        else if has("landmine", "t-bar row") { need(.landmine) }
        else if !machine && !has("dumbbell", "kettlebell", "band") {
            let squat = has("squat") && !has("goblet", "split", "pistol", "bodyweight", "air", "jump")
            if has("barbell", "deadlift", "overhead press", "good morning", "clean", "snatch") || squat {
                need(.barbell)
                if squat || has("overhead press") { need(.rack) }
            }
        }
        // Benches
        if has("preacher") { need(.preacherBench) }
        if has("back extension", "hyperextension", "ghd") { need(.backExtension) }
        if !machine && !has("bench dip") {
            if has("incline", "decline", "seated incline") { need(.adjustableBench) }
            else if has("bench", "lying", "skull") && !has("leg raise") { need(.bench, .adjustableBench) }
            else if has("seated") && has("dumbbell", "barbell") { need(.adjustableBench, .bench) }
        }
        return result
    }
}

/// Gyms kept as JSON in UserDefaults (restored 28 Dec: dropped by mistake in b853e55).
enum GymStore {
    static let listKey = "gyms.list"
    static let currentKey = "gyms.current"
    /// Within this distance of a saved gym location, that gym is picked on Start.
    static let nearbyMeters: CLLocationDistance = 250

    private static var d: UserDefaults { .standard }

    static var gyms: [Gym] {
        get {
            guard let data = d.data(forKey: listKey),
                  let list = try? JSONDecoder().decode([Gym].self, from: data) else { return [] }
            return list
        }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: listKey) }
    }

    /// The gym of the workout in progress, else the last one picked. nil: no gym (default setup).
    static var currentID: UUID? {
        get { d.string(forKey: currentKey).flatMap(UUID.init(uuidString:)) }
        set { d.set(newValue?.uuidString ?? "", forKey: currentKey) }
    }

    static var current: Gym? {
        guard let id = currentID else { return nil }
        return gyms.first { $0.id == id }
    }

    static func gym(_ id: UUID?) -> Gym? {
        guard let id else { return nil }
        return gyms.first { $0.id == id }
    }

    static func save(_ gym: Gym) {
        var list = gyms
        if let index = list.firstIndex(where: { $0.id == gym.id }) { list[index] = gym } else { list.append(gym) }
        gyms = list
    }

    static func delete(_ id: UUID) {
        gyms = gyms.filter { $0.id != id }
        if currentID == id { currentID = nil }
    }

    /// Edits the current gym in place (nothing happens without one).
    static func updateCurrent(_ change: (inout Gym) -> Void) {
        guard var gym = current else { return }
        change(&gym)
        save(gym)
    }

    /// The closest saved gym within `nearbyMeters` of a location.
    static func nearest(to location: CLLocation) -> Gym? {
        gyms.compactMap { gym in gym.location.map { (gym, $0.distance(from: location)) } }
            .filter { $0.1 <= nearbyMeters }
            .min { $0.1 < $1.1 }?.0
    }

    static var anyHasLocation: Bool { gyms.contains { $0.location != nil } }
}
