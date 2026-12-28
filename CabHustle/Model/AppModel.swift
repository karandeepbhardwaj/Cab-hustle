import CoreLocation
import SwiftUI

extension Provider {
    var color: Color { self == .uber ? .white : Color(red: 1, green: 0.27, blue: 0.75) }
    /// Text drawn on top of `color`.
    var onColor: Color { .black }

    /// Opens the app with the trip filled in, or its website or store page if it isn't installed.
    @MainActor
    func openApp(for trip: Trip) async {
        if await !UIApplication.shared.open(appURL(for: trip)) {
            await UIApplication.shared.open(fallbackURL(for: trip))
        }
    }
}

extension Place {
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

/// How fares are collected.
enum Mode: String, CaseIterable, Identifiable {
    /// Cab Hustle does the checking: Uber's web page, then a hop into Lyft.
    case auto
    /// You flip between the real apps while a screen recording is read as you go.
    case live

    var id: String { rawValue }
    var title: String { self == .auto ? "Auto" : "Live" }
    var summary: String {
        self == .auto ? "Checks both apps for you" : "Watches while you flip between apps"
    }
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
