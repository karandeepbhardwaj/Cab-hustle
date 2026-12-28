import SwiftUI

enum Provider: String, CaseIterable, Codable, Identifiable {
    case uber, lyft

    var id: String { rawValue }
    var name: String { self == .uber ? "Uber" : "Lyft" }
    var other: Provider { self == .uber ? .lyft : .uber }
    var color: Color { self == .uber ? .white : Color(red: 1, green: 0.27, blue: 0.75) }
    /// Text drawn on top of `color`.
    var onColor: Color { .black }

    var homeURL: URL {
        URL(string: self == .uber ? "https://m.uber.com/looking" : "https://ride.lyft.com/")!
    }

    /// The provider's own web page with the trip filled in. This is what we read fares from.
    func webURL(for trip: Trip) -> URL {
        switch self {
        case .uber:
            // developer.uber.com/docs/rides/deep-linking-standard
            Self.url("https://m.uber.com/looking", [
                ("pickup", Self.uberLocation(trip.pickup)),
                ("drop[0]", Self.uberLocation(trip.destination)),
            ])
        case .lyft:
            // Same parameters as Lyft's own iOS SDK (LyftDeepLink.swift).
            Self.url("https://ride.lyft.com/u", lyftItems(trip))
        }
    }

    /// Opens the installed app with the trip filled in.
    func appURL(for trip: Trip) -> URL {
        switch self {
        case .uber: Self.url("uber://", uberItems(trip))
        case .lyft: Self.url("lyft://ridetype", lyftItems(trip))
        }
    }

    /// Used when the app isn't installed.
    func fallbackURL(for trip: Trip) -> URL {
        switch self {
        case .uber: Self.url("https://m.uber.com/ul/", uberItems(trip))
        case .lyft: webURL(for: trip)
        }
    }

    private func uberItems(_ trip: Trip) -> [(String, String)] {
        [("action", "setPickup")]
            + Self.uberPoint("pickup", trip.pickup)
            + Self.uberPoint("dropoff", trip.destination)
    }

    private static func uberPoint(_ key: String, _ place: Place) -> [(String, String)] {
        [
            ("\(key)[latitude]", String(place.latitude)),
            ("\(key)[longitude]", String(place.longitude)),
            ("\(key)[nickname]", place.name),
            ("\(key)[formatted_address]", place.address.isEmpty ? place.name : place.address),
        ]
    }

    private func lyftItems(_ trip: Trip) -> [(String, String)] {
        [
            ("id", "lyft"),
            ("pickup[latitude]", String(trip.pickup.latitude)),
            ("pickup[longitude]", String(trip.pickup.longitude)),
            ("destination[latitude]", String(trip.destination.latitude)),
            ("destination[longitude]", String(trip.destination.longitude)),
        ]
    }

    private static func uberLocation(_ place: Place) -> String {
        struct Location: Encodable {
            let latitude, longitude: Double
            let addressLine1, addressLine2: String
        }
        let location = Location(latitude: place.latitude, longitude: place.longitude,
                                addressLine1: place.name, addressLine2: place.address)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(location)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    private static func url(_ base: String, _ items: [(String, String)]) -> URL {
        // Stricter than URLComponents, which leaves "+" and "/" alone inside values.
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let query = items.map { key, value in
            let encodedKey = key.addingPercentEncoding(withAllowedCharacters: safe) ?? key
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: safe) ?? ""
            return "\(encodedKey)=\(encodedValue)"
        }
        return URL(string: base + "?" + query.joined(separator: "&"))!
    }
}
