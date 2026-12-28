import Foundation
import Testing
@testable import CabHustle

struct LiveTrackerTests {
    private func screen(_ rides: [(String, String)], extra: [String] = []) -> [ScreenshotReader.Line] {
        rides.enumerated().flatMap { index, ride in
            let y = 0.4 + Double(index) * 0.1
            return [
                ScreenshotReader.Line(text: ride.0, box: CGRect(x: 0.2, y: y, width: 0.2, height: 0.02)),
                ScreenshotReader.Line(text: ride.1, box: CGRect(x: 0.8, y: y, width: 0.1, height: 0.02)),
            ]
        } + extra.map { .init(text: $0, box: CGRect(x: 0.1, y: 0.05, width: 0.5, height: 0.02)) }
    }

    @Test func believesAFareOnlyOnTheSecondLook() {
        var tracker = LiveTracker()
        #expect(tracker.ingest(screen([("UberX", "$24.10")])) == nil)
        #expect(tracker.quotes.isEmpty)
        guard case .found(let quote) = tracker.ingest(screen([("UberX", "$24.10")])) else {
            Issue.record("Expected the first fare")
            return
        }
        #expect(quote.provider == .uber)
        #expect(quote.fare.cents == 2410)
    }

    @Test func comparesOnceBothAppsAreSeenAndStaysQuietUntilItChanges() {
        var tracker = LiveTracker()
        let uber = screen([("UberX", "$24.10")])
        let lyft = screen([("Lyft", "$20.70")])
        _ = tracker.ingest(uber); _ = tracker.ingest(uber); _ = tracker.ingest(lyft)
        guard case .verdict(let verdict) = tracker.ingest(lyft) else {
            Issue.record("Expected a verdict")
            return
        }
        #expect(verdict.winner?.provider == .lyft)
        #expect(verdict.savingCents == 340)
        #expect(tracker.ingest(lyft) == nil)

        // Back to Uber, and it has dropped.
        let cheaper = screen([("UberX", "$19.80")])
        #expect(tracker.ingest(cheaper) == nil)
        guard case .verdict(let flipped) = tracker.ingest(cheaper) else {
            Issue.record("Expected a new verdict")
            return
        }
        #expect(flipped.winner?.provider == .uber)
        #expect(tracker.history.map(\.cents) == [2410, 2070, 1980])
    }

    @Test func ignoresScreensThatNameBothApps() {
        let own = screen([("UberX", "$24.10")], extra: ["Lyft saves you $3.40"])
        #expect(LiveTracker.appShowing(in: own) == nil)
        #expect(LiveTracker.appShowing(in: screen([("Weather", "12")])) == nil)
    }

    @Test func forgetsStaleFares() {
        var tracker = LiveTracker()
        let start = Date(timeIntervalSince1970: 0), later = start + LiveTracker.shelfLife + 60
        let uber = screen([("UberX", "$24.10")]), lyft = screen([("Lyft", "$20.70")])
        _ = tracker.ingest(uber, at: start); _ = tracker.ingest(uber, at: start)
        _ = tracker.ingest(lyft, at: later)
        guard case .found = tracker.ingest(lyft, at: later) else {
            Issue.record("An old Uber fare shouldn't be compared")
            return
        }
    }

    @Test func noticesPointAtTheRightApp() {
        let uber = Quote(provider: .uber, category: .standard, rideName: "UberX", fare: Fare(cents: 2410), etaMinutes: nil)
        let lyft = Quote(provider: .lyft, category: .standard, rideName: "Lyft", fare: Fare(cents: 2070), etaMinutes: nil)
        #expect(LiveNotice.content(for: .found(uber)).userInfo[LiveNotice.openKey] as? String == "lyft")
        let verdict = LiveNotice.content(for: .verdict(.init(category: .standard, uber: uber, lyft: lyft)))
        #expect(verdict.title == "Lyft is $3.40 cheaper")
        #expect(verdict.userInfo[LiveNotice.openKey] as? String == "lyft")
    }

    /// The recorder uses the fast reader to stay within its memory limit, so check it can cope.
    @Test func fastReaderHandlesBothApps() async throws {
        for (image, provider) in [(await Fixtures.uberScreen(), Provider.uber), (await Fixtures.lyftScreen(), .lyft)] {
            let lines = try ScreenshotReader.recognize(image, level: .fast)
            let seen = lines.map(\.text).joined(separator: " | ")
            #expect(LiveTracker.appShowing(in: lines) == provider, "Saw: \(seen)")
            let standard = ScreenshotReader.rides(in: lines).first { RideCategory(rideName: $0.name) == .standard }
            #expect(standard.flatMap { Fare(parsing: $0.price) }?.cents == (provider == .uber ? 5264 : 4872), "Saw: \(seen)")
        }
    }

    @Test func snapshotSurvivesTheTripToDisk() throws {
        let quote = Quote(provider: .uber, category: .xl, rideName: "UberXL", fare: Fare(cents: 3100), etaMinutes: 4)
        let snapshot = LiveStore.Snapshot(quotes: [LiveQuote(quote: quote, date: .distantPast)],
                                          history: [PricePoint(provider: .uber, category: .xl, cents: 3100, date: .distantPast)],
                                          heartbeat: .distantPast)
        let copy = try JSONDecoder().decode(LiveStore.Snapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(copy == snapshot)
    }
}
