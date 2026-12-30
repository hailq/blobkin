import BlobkinCore
import CoreLocation

/// Asks macOS where this Mac is. The first time, macOS asks the person whether Blobkin may know.
@MainActor
final class Whereabouts: NSObject, CLLocationManagerDelegate {
    enum Answer: Equatable { case here(City), refused, unknown }

    /// Someone changed their mind in System Settings.
    var onAllowed: () -> Void = {}
    private let manager = CLLocationManager()
    private var done: ((Answer) -> Void)?, limit: Timer?
    /// --here ok, no, lost or slow: a made-up answer for tests.
    private static let pretend = option("--here")
    /// macOS only answers real apps, not the bare program. The demo never asks.
    static var possible: Bool { pretend != nil || Bundle.main.bundleIdentifier != nil && option("--demo") == nil }

    override init() { super.init(); manager.delegate = self; manager.desiredAccuracy = kCLLocationAccuracyKilometer }

    var allowed: Bool { manager.authorizationStatus == .authorizedAlways }
    var refused: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    /// Answers once, and only the last one who asked.
    func look(_ answer: @escaping (Answer) -> Void) {
        let asked = done != nil
        done = answer
        if asked { return }
        if let p = Self.pretend {
            guard p != "slow" else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in finish(p == "ok" ? .here(City(here: ["London"], region: ["England", "United Kingdom"], lat: 51.5085, lon: -0.1257)) : p == "no" ? .refused : .unknown) }
            return
        }
        go()
    }

    private func go() {
        guard done != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization() // waits as long as the person needs
        case .denied, .restricted: finish(.refused)
        default:
            guard limit == nil else { return }
            manager.requestLocation()
            limit = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.finish(.unknown) } }
        }
    }
    private func finish(_ a: Answer) {
        limit?.invalidate(); limit = nil; manager.stopUpdatingLocation()
        let d = done; done = nil
        d?(a)
    }

    /// Only the rounded position is used, also to ask Apple for the name of the place.
    private func name(_ at: CLLocationCoordinate2D) {
        let c = City(here: [], region: [], lat: at.latitude, lon: at.longitude)
        CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: at.latitude.rounded(to: 100), longitude: at.longitude.rounded(to: 100)), preferredLocale: Locale(identifier: "en_US")) { [weak self] found, _ in
            let p = found?.first
            let named = p.map { City(here: [$0.locality, $0.subAdministrativeArea, $0.administrativeArea, $0.name], region: [$0.administrativeArea, $0.country], lat: at.latitude, lon: at.longitude) }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.finish(.here(named ?? c)) } }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { MainActor.assumeIsolated { if done != nil { go() } else if allowed { onAllowed() } } }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { if done != nil, let l = locations.last { name(l.coordinate) } }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { finish((error as? CLError)?.code == .denied ? .refused : .unknown) }
    }
}
