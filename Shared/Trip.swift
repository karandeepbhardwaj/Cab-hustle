import Foundation

struct Place: Hashable, Codable, Identifiable {
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double

    var id: String { "\(name)|\(latitude)|\(longitude)" }
}

struct Trip: Hashable, Codable {
    var pickup: Place
    var destination: Place
}
