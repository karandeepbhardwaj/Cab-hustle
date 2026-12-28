import Foundation

/// A Canadian fare in cents. Some rides quote a range; `cents` is always the low end.
struct Fare: Hashable, Codable {
    let cents: Int
    var highCents: Int?

    var text: String {
        guard let highCents, highCents != cents else { return Self.format(cents) }
        return "\(Self.format(cents))–\(Self.format(highCents))"
    }

    static func format(_ cents: Int) -> String {
        String(format: "$%d.%02d", cents / 100, cents % 100)
    }

    /// Reads "CA$18.42", "$18", "18,42 $" (Montréal, in French) and "$18–22".
    init?(parsing raw: String) {
        let pattern = /(\d{1,4})(?:[.,](\d{2}))?/
        let amounts = raw.matches(of: pattern).compactMap { match -> Int? in
            guard let dollars = Int(match.1) else { return nil }
            let cents = match.2.flatMap { Int($0) } ?? 0
            return dollars * 100 + cents
        }
        // No Toronto or Montréal ride costs under $2, so anything lower is a stray number.
        guard raw.contains("$"), let low = amounts.first, low >= 200 else { return nil }
        cents = low
        highCents = amounts.count > 1 && amounts[1] > low ? amounts[1] : nil
    }

    init(cents: Int) {
        self.cents = cents
        highCents = nil
    }
}
