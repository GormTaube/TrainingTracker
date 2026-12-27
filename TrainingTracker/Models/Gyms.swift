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
    /// Per exercise name: not available here, or its own step here.
    var exercises: [String: GymExercise] = [:]

    var location: CLLocation? {
        guard let latitude, let longitude else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }

    func isMissing(_ exercise: String) -> Bool { exercises[exercise]?.notHere ?? false }

    /// A new gym starts from the current default setup.
    static func new(named name: String) -> Gym {
        Gym(name: name, barKg: GymSettings.defaultBarKg, plates: GymSettings.defaultPlatesSetting,
            collar: GymSettings.defaultCollar, barbellStep: GymSettings.defaultBarbellStep,
            dumbbellStep: GymSettings.defaultDumbbellStep, machineStep: GymSettings.defaultMachineStep)
    }
}

struct GymExercise: Codable, Hashable {
    var notHere = false
    var step: Double?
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
