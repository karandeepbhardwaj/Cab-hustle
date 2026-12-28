import Foundation

/// Turns a stream of screens into fares. It works out which app is showing, only believes a fare it has
/// read twice, and says when there's something worth telling you.
struct LiveTracker {
    enum Event: Equatable {
        /// The first fare from one app, with nothing to compare it to yet.
        case found(Quote)
        case verdict(Verdict)
    }

    struct Verdict: Equatable {
        let category: RideCategory
        let uber: Quote
        let lyft: Quote

        /// Nil when they cost the same.
        var winner: Quote? {
            uber.fare.cents == lyft.fare.cents ? nil : (uber.fare.cents < lyft.fare.cents ? uber : lyft)
        }
        var savingCents: Int { abs(uber.fare.cents - lyft.fare.cents) }
    }

    /// Fares older than this aren't worth comparing.
    static let shelfLife: TimeInterval = 10 * 60
    /// Changes smaller than this don't deserve another notification.
    static let worthMentioning = 25

    private(set) var quotes: [LiveQuote] = []
    private(set) var history: [PricePoint] = []
    private var unconfirmed: [Provider: [RideCategory: Int]] = [:]
    private var lastVerdict: Verdict?

    mutating func ingest(_ lines: [ScreenshotReader.Line], at now: Date = .now) -> Event? {
        guard let provider = Self.appShowing(in: lines) else { return nil }
        let seen = PageReading(rides: ScreenshotReader.rides(in: lines), signIn: false, challenge: false, unavailable: false)
            .quotes(from: provider)
        guard !seen.isEmpty else { return nil }

        let previous = unconfirmed[provider] ?? [:]
        unconfirmed[provider] = Dictionary(uniqueKeysWithValues: seen.map { ($0.category, $0.fare.cents) })
        let confirmed = seen.filter { previous[$0.category] == $0.fare.cents }
        guard !confirmed.isEmpty else { return nil }

        let isFirst = !quotes.contains { $0.quote.provider == provider }
        quotes.removeAll { now.timeIntervalSince($0.date) > Self.shelfLife }
        for quote in confirmed {
            let old = quotes.first { $0.quote.id == quote.id }
            if old?.quote.fare.cents != quote.fare.cents {
                history.append(PricePoint(provider: provider, category: quote.category, cents: quote.fare.cents, date: now))
            }
            quotes.removeAll { $0.quote.id == quote.id }
            quotes.append(LiveQuote(quote: quote, date: now))
        }
        history = history.suffix(200)

        if let verdict = verdict() {
            defer { lastVerdict = verdict }
            return isNews(verdict) ? .verdict(verdict) : nil
        }
        guard isFirst else { return nil }
        return (confirmed.first { $0.category == .standard } ?? confirmed.first).map(Event.found)
    }

    /// Standard rides if both apps have one, otherwise the first kind they share.
    private func verdict() -> Verdict? {
        for category in RideCategory.allCases {
            func quote(_ provider: Provider) -> Quote? {
                quotes.first { $0.quote.provider == provider && $0.quote.category == category }?.quote
            }
            if let uber = quote(.uber), let lyft = quote(.lyft) {
                return Verdict(category: category, uber: uber, lyft: lyft)
            }
        }
        return nil
    }

    private func isNews(_ verdict: Verdict) -> Bool {
        guard let last = lastVerdict, last.category == verdict.category else { return true }
        return last.winner?.provider != verdict.winner?.provider
            || abs(last.uber.fare.cents - verdict.uber.fare.cents) >= Self.worthMentioning
            || abs(last.lyft.fare.cents - verdict.lyft.fare.cents) >= Self.worthMentioning
    }

    /// Each app names itself on its ride list and never names the other. A screen with both names is
    /// Cab Hustle itself, or one of our notifications over the top, so it's skipped.
    static func appShowing(in lines: [ScreenshotReader.Line]) -> Provider? {
        func mentions(_ words: [String]) -> Bool {
            lines.contains { line in
                let text = line.text.lowercased()
                return words.contains { text.contains($0) }
            }
        }
        let uber = mentions(["uber"])
        let lyft = mentions(["lyft", "extra comfort", "priority pickup"])
        guard uber != lyft else { return nil }
        return uber ? .uber : .lyft
    }
}

struct LiveQuote: Codable, Equatable {
    let quote: Quote
    let date: Date
}
