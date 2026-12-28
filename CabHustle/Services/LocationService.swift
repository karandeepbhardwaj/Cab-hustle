import CoreLocation
import Observation

@MainActor @Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private(set) var current: Place?
    private(set) var isDenied = false

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let geocoder = CLGeocoder()

    override init() {
        super.init()
        #if DEBUG
        if Fixtures.isActive {
            current = Fixtures.pickup
            return
        }
        #endif
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    func request() {
        #if DEBUG
        if Fixtures.isActive { return }
        #endif
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: isDenied = true
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            isDenied = status == .denied || status == .restricted
            if status == .authorizedWhenInUse || status == .authorizedAlways { self.manager.requestLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in await update(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func update(_ location: CLLocation) async {
        let mark = try? await geocoder.reverseGeocodeLocation(location).first
        let street = [mark?.subThoroughfare, mark?.thoroughfare].compactMap { $0 }.joined(separator: " ")
        let name = street.isEmpty ? (mark?.name ?? "Current location") : street
        current = Place(
            name: name,
            address: [name, mark?.locality, mark?.administrativeArea].compactMap { $0 }.joined(separator: ", "),
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude)
    }
}
