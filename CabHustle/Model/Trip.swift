import CoreLocation

struct Place: Hashable, Codable, Identifiable {
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double

    var id: String { "\(name)|\(latitude)|\(longitude)" }
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var location: CLLocation { .init(latitude: latitude, longitude: longitude) }
}

struct Trip: Hashable {
    var pickup: Place
    var destination: Place
}

/// Where to centre search when we don't know where you are.
enum City: String, CaseIterable, Identifiable {
    case toronto, montreal

    var id: String { rawValue }
    var name: String { self == .toronto ? "Toronto" : "Montréal" }
    var coordinate: CLLocationCoordinate2D {
        self == .toronto
            ? .init(latitude: 43.6532, longitude: -79.3832)
            : .init(latitude: 45.5019, longitude: -73.5674)
    }
}
