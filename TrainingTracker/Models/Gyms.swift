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
    /// -1 = none, 0 = clips (drawn, no weight), 2.5 = competition collars.
    var collar: Double = 0
    var barbellStep: Double = 2.5
    var dumbbellStep: Double = 2
    var machineStep: Double = 5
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
            collar: GymSettings.defaultCollar, barbellStep: GymSettings.defaultBarbellStep,
            dumbbellStep: GymSettings.defaultDumbbellStep, machineStep: GymSettings.defaultMachineStep)
    }
}

struct GymExercise: Codable, Hashable {
    /// Set by hand: true = can be done here, false = can't. nil = by the gym's equipment.
    var available: Bool?
    var step: Double?

    var isEmpty: Bool { available == nil && step == nil }
}

/// Equipment a gym can have. Exercises need it by name (`needs`), so ticking what a gym has
/// is enough to know what can be done there.
enum GymEquipment: String, Codable, CaseIterable, Identifiable {
    case barbell, rack, bench, dumbbells, kettlebells, cable, latPulldown, legPress,
         legExtension, legCurl, smith, machines, pullUpBar, dipBars, bands

    var id: String { rawValue }

    var title: String {
        switch self {
        case .barbell: "Barbell and plates"
        case .rack: "Squat rack"
        case .bench: "Bench"
        case .dumbbells: "Dumbbells"
        case .kettlebells: "Kettlebells"
        case .cable: "Cable station"
        case .latPulldown: "Lat pulldown"
        case .legPress: "Leg press"
        case .legExtension: "Leg extension"
        case .legCurl: "Leg curl"
        case .smith: "Smith machine"
        case .machines: "Other machines"
        case .pullUpBar: "Pull-up bar"
        case .dipBars: "Dip bars"
        case .bands: "Bands"
        }
    }

    /// A home gym to start from: dumbbells, a bench and a pull-up bar.
    static let home: Set<GymEquipment> = [.dumbbells, .bench, .pullUpBar]

    /// What an exercise needs, from its name: each inner list is one need, met by any of its
    /// items (a pulldown works on a lat pulldown or a cable station). Empty = bodyweight.
    static func needs(_ name: String) -> [[GymEquipment]] {
        let n = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }
        var result: [[GymEquipment]] = []
        if has("smith") { return [[.smith]] }
        if has("pulldown", "pull down") && !has("straight") { result.append([.latPulldown, .cable]) }
        else if has("cable", "push down", "pushdown", "face pull", "crossover") { result.append([.cable]) }
        if has("leg press", "hack squat") { result.append([.legPress]) }
        if has("leg extension") { result.append([.legExtension]) }
        if has("leg curl") && !has("nordic") { result.append([.legCurl]) }
        if has("machine", "pec deck", "chest press") { result.append([.machines]) }
        if has("pull up", "pull-up", "pullup", "chin up", "chin-up", "chinup") { result.append([.pullUpBar]) }
        if has("bench dip") { result.append([.bench]) }
        else if has(" dip", "dips") || n.hasPrefix("dip") { result.append([.dipBars]) }
        if has("kettlebell") { result.append([.kettlebells]) }
        if has("dumbbell") { result.append([.dumbbells]) }
        if has("band") { result.append([.bands]) }
        let barbell = has("barbell", "deadlift", "ez-bar", "ez bar", "overhead press", "good morning")
            || (has("squat") && !has("goblet", "split", "pistol", "bodyweight", "air", "hack", "dumbbell"))
        if barbell && !has("dumbbell", "kettlebell", "cable", "machine") {
            result.append([.barbell])
            if has("squat", "overhead press") && !has("deadlift") { result.append([.rack]) }
        }
        if has("bench") && !has("bench dip") && !result.contains([.bench]) { result.append([.bench]) }
        return result
    }
}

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
