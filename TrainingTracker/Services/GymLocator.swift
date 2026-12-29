import CoreLocation

/// One-off location for picking the gym on Start and for saving a gym's place. Asks for
/// "while using" permission only when a gym's location is first saved (never otherwise).
@MainActor
final class GymLocator: NSObject, CLLocationManagerDelegate {
    static let shared = GymLocator()
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []
    private var authWaiting: [CheckedContinuation<Void, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isAllowed: Bool {
        let status = manager.authorizationStatus
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }

    var isDenied: Bool {
        let status = manager.authorizationStatus
        return status == .denied || status == .restricted
    }

    /// Asks for permission if it was never asked, then gets one location (nil if not allowed).
    func locate(asking: Bool) async -> CLLocation? {
        if manager.authorizationStatus == .notDetermined {
            guard asking else { return nil }
            await withCheckedContinuation { authWaiting.append($0); manager.requestWhenInUseAuthorization() }
        }
        guard isAllowed else { return nil }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            if waiting.count == 1 { manager.requestLocation() }
        }
    }

    /// The saved gym you're at now, if any (without asking for permission).
    func gymHere() async -> Gym? {
        guard GymStore.anyHasLocation, isAllowed, let here = await locate(asking: false) else { return nil }
        return GymStore.nearest(to: here)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        Task { @MainActor in
            let list = authWaiting
            authWaiting = []
            list.forEach { $0.resume() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last
        Task { @MainActor in finish(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in finish(nil) }
    }

    private func finish(_ location: CLLocation?) {
        let list = waiting
        waiting = []
        list.forEach { $0.resume(returning: location) }
    }
}
