import MapKit
import Observation

@MainActor @Observable
final class PlaceSearch: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private(set) var hasFailed = false
    var query = "" {
        didSet {
            hasFailed = false
            if query.trimmingCharacters(in: .whitespaces).isEmpty { suggestions = [] }
            completer.queryFragment = query
        }
    }

    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func centre(on coordinate: CLLocationCoordinate2D) {
        completer.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 70_000, longitudinalMeters: 70_000)
    }

    func resolve(_ suggestion: MKLocalSearchCompletion) async -> Place? {
        let request = MKLocalSearch.Request(completion: suggestion)
        request.region = completer.region
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else {
            hasFailed = true
            return nil
        }
        let coordinate = item.placemark.coordinate
        return Place(name: suggestion.title,
                     address: item.placemark.title ?? suggestion.subtitle,
                     latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated {
            suggestions = query.isEmpty ? [] : Array(self.completer.results.prefix(8))
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { hasFailed = !query.isEmpty }
    }
}
