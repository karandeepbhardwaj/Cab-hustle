import Foundation
import Testing
import WebKit
@testable import CabHustle

struct FareParsingTests {
    @Test(arguments: [
        ("CA$18.42", 1842), ("$18", 1800), ("18,42 $", 1842), ("18,42\u{a0}$", 1842), ("$112.05", 11205),
    ])
    func readsSinglePrices(raw: String, cents: Int) {
        #expect(Fare(parsing: raw)?.cents == cents)
        #expect(Fare(parsing: raw)?.highCents == nil)
    }

    @Test func readsRanges() {
        let fare = Fare(parsing: "$18–22")
        #expect(fare?.cents == 1800)
        #expect(fare?.highCents == 2200)
        #expect(fare?.text == "$18.00–$22.00")
    }

    @Test(arguments: ["", "Free", "3 min", "$0.00", "$1.50"])
    func rejectsNonFares(raw: String) {
        #expect(Fare(parsing: raw) == nil)
    }

    @Test(arguments: [
        ("UberX", RideCategory.standard), ("Lyft", .standard), ("Wait & Save", .saver),
        ("Attendez et économisez", .saver), ("Extra Comfort", .comfort), ("Comfort Electric", .green),
        ("UberXL", .xl), ("Black SUV", .premiumXL), ("Uber Black", .premium), ("UberX Share", .shared),
        ("Priority Pickup", .priority), ("Uber Pet", .pet),
    ])
    func groupsEquivalentRides(name: String, category: RideCategory) {
        #expect(RideCategory(rideName: name) == category)
    }

    @Test func ignoresThingsThatAreNotRides() {
        #expect(RideCategory(rideName: "Uber Cash") == nil)
    }

    @Test func duelPicksTheCheaperSide() {
        func quote(_ provider: Provider, _ cents: Int) -> Quote {
            Quote(provider: provider, category: .standard, rideName: "", fare: Fare(cents: cents), etaMinutes: nil)
        }
        let duel = Duel(category: .standard, uber: quote(.uber, 2100), lyft: quote(.lyft, 1850))
        #expect(duel.winner?.provider == .lyft)
        #expect(duel.savingCents == 250)
        #expect(Duel(category: .standard, uber: quote(.uber, 2000), lyft: quote(.lyft, 2000)).winner == nil)
        #expect(Duel(category: .standard, uber: quote(.uber, 2000), lyft: nil).winner == nil)
    }
}

struct TripLinkTests {
    let trip = Trip(
        pickup: Place(name: "Café & Bar", address: "1 Rue St-Denis, Montréal", latitude: 45.5, longitude: -73.5),
        destination: Place(name: "Gare Centrale", address: "", latitude: 45.49, longitude: -73.56))

    private func items(_ url: URL) -> [String: String] {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") })
    }

    @Test func uberWebLinkCarriesBothEnds() throws {
        let items = items(Provider.uberWebURL(for: trip))
        let pickup = try #require(JSONSerialization.jsonObject(with: Data(items["pickup"]!.utf8)) as? [String: Any])
        #expect(pickup["addressLine1"] as? String == "Café & Bar")
        #expect(pickup["latitude"] as? Double == 45.5)
        #expect(items["drop[0]"]?.contains("Gare Centrale") == true)
    }

    @Test func appLinksCarryBothEnds() {
        let uber = items(Provider.uber.appURL(for: trip))
        #expect(uber["action"] == "setPickup")
        #expect(uber["pickup[nickname]"] == "Café & Bar")
        #expect(uber["dropoff[formatted_address]"] == "Gare Centrale")
        let lyft = Provider.lyft.appURL(for: trip)
        #expect(lyft.scheme == "lyft")
        #expect(items(lyft)["destination[latitude]"] == "45.49")
    }
}

/// Runs the real extractor in the real web view.
@MainActor
struct ExtractorTests {
    private func read(_ html: String, as provider: Provider) async throws -> PageReading {
        let session = ProviderSession(provider: provider)
        session.webView.loadHTMLString(html, baseURL: Provider.uberHome)
        var last: PageReading?
        for _ in 0..<60 {
            try await Task.sleep(for: .milliseconds(200))
            last = await session.read()
            if let last, last.signIn || !last.rides.isEmpty { return last }
        }
        return try #require(last)
    }

    @Test func readsUberAndSkipsStruckOutPrices() async throws {
        let quotes = try await read(Fixtures.uber(), as: .uber).quotes(from: .uber)
        #expect(quotes.first?.fare.cents == 5264)
        #expect(quotes.first?.etaMinutes == 3)
        #expect(Set(quotes.map(\.category)) == [.standard, .comfort, .xl, .saver, .premium])
    }

    @Test func readsPricesSplitAcrossElements() async throws {
        let html = """
        <div role="button"><h3>UberX</h3><div><span>$</span><span>48</span><span>.72</span></div></div>
        <div role="button"><h3>UberXL</h3><div>$<b>74.90</b></div></div>
        """
        let quotes = try await read(html, as: .uber).quotes(from: .uber)
        #expect(quotes.map(\.fare.cents) == [4872, 7490])
    }

    @Test func readsFrenchPages() async throws {
        let html = """
        <div><div><p>Attendez et économisez</p><p>12,34&nbsp;$</p></div><div><p>UberX</p><p>15,10&nbsp;$</p></div></div>
        """
        let quotes = try await read(html, as: .uber).quotes(from: .uber)
        #expect(quotes.map(\.fare.cents) == [1510, 1234])
    }

    @Test func noticesSignIn() async throws {
        #expect(try await read(Fixtures.signInPage, as: .uber).signIn)
    }
}

struct ScreenshotTests {
    private func line(_ text: String, x: CGFloat, y: CGFloat) -> ScreenshotReader.Line {
        .init(text: text, box: CGRect(x: x, y: y, width: 0.2, height: 0.02))
    }

    @Test func pairsNamesWithPricesOnTheSameRow() {
        let rides = ScreenshotReader.rides(in: [
            line("You save $4.00", x: 0.1, y: 0.40), line("9:41", x: 0.1, y: 0.02),
            line("Lyft", x: 0.2, y: 0.50), line("$18.42", x: 0.8, y: 0.50), line("4 min", x: 0.2, y: 0.53),
            line("$22.10", x: 0.8, y: 0.53),
            line("Wait & Save $14.10", x: 0.2, y: 0.60),
            line("Select Lyft", x: 0.4, y: 0.92),
        ])
        #expect(rides == [
            .init(name: "Lyft", price: "$18.42", eta: 4),
            .init(name: "Wait & Save", price: "$14.10", eta: nil),
        ])
    }

    @Test func copesWithAMisreadDollarSign() {
        let rides = ScreenshotReader.rides(in: [
            line("Lyft", x: 0.2, y: 0.50), line("S18.42", x: 0.8, y: 0.50),
            line("XL", x: 0.2, y: 0.60), line("531.10", x: 0.8, y: 0.60),
        ])
        #expect(rides == [.init(name: "Lyft", price: "$18.42", eta: nil)])
    }

    @Test func readsARenderedScreen() async throws {
        let screen = await Fixtures.lyftScreen()
        let seen = try ScreenshotReader.recognize(screen).map(\.text).joined(separator: " | ")
        let quotes = try await ScreenshotReader.quotes(in: screen, from: .lyft)
        #expect(Dictionary(uniqueKeysWithValues: quotes.map { ($0.category, $0.fare.cents) })
            == [.standard: 4872, .saver: 4415, .comfort: 6655, .xl: 7490], "Saw: \(seen)")
        #expect(quotes.first?.etaMinutes == 5)
    }
}
