import Foundation

struct Quote: Hashable, Codable, Identifiable {
    let provider: Provider
    let category: RideCategory
    let rideName: String
    let fare: Fare
    let etaMinutes: Int?

    var id: String { "\(provider.rawValue)-\(category.rawValue)" }
}

struct PricePoint: Identifiable, Hashable, Codable {
    var id = UUID()
    let provider: Provider
    let category: RideCategory
    let cents: Int
    let date: Date
}

/// What the page told us. Mirrors the JSON from FareExtractor.js.
struct PageReading: Decodable, Equatable {
    struct Ride: Decodable, Equatable {
        let name: String
        let price: String
        let eta: Int?
    }

    let rides: [Ride]
    let signIn: Bool
    let challenge: Bool
    let unavailable: Bool

    /// One quote per category: the cheapest, if the page lists a ride twice.
    func quotes(from provider: Provider) -> [Quote] {
        var best: [RideCategory: Quote] = [:]
        for ride in rides {
            guard let category = RideCategory(rideName: ride.name), let fare = Fare(parsing: ride.price) else { continue }
            if let existing = best[category], existing.fare.cents <= fare.cents { continue }
            best[category] = Quote(provider: provider, category: category, rideName: ride.name,
                                   fare: fare, etaMinutes: ride.eta)
        }
        return RideCategory.allCases.compactMap { best[$0] }
    }
}

/// Uber against Lyft for one kind of ride.
struct Duel: Equatable {
    let category: RideCategory
    let uber: Quote?
    let lyft: Quote?

    subscript(provider: Provider) -> Quote? { provider == .uber ? uber : lyft }

    /// Nil when only one side has a fare, or they tie.
    var winner: Quote? {
        guard let uber, let lyft, uber.fare.cents != lyft.fare.cents else { return nil }
        return uber.fare.cents < lyft.fare.cents ? uber : lyft
    }

    var cheapest: Quote? { winner ?? uber ?? lyft }

    var savingCents: Int {
        guard let uber, let lyft else { return 0 }
        return abs(uber.fare.cents - lyft.fare.cents)
    }
}
