#if DEBUG
import Foundation

/// Stand-in pages and places for tests and screenshots. Launch with `-fixtures`.
/// Compiled out of release builds, so TestFlight only ever shows real fares.
enum Fixtures {
    static let isActive = ProcessInfo.processInfo.arguments.contains("-fixtures")
    static let isSignedOut = ProcessInfo.processInfo.arguments.contains("-fixtures-signed-out")

    static let pickup = Place(name: "Union Station", address: "65 Front St W, Toronto, ON",
                              latitude: 43.6453, longitude: -79.3806)
    static let recents = [
        Place(name: "Toronto Pearson Airport", address: "6301 Silver Dart Dr, Mississauga, ON",
              latitude: 43.6777, longitude: -79.6248),
        Place(name: "Distillery District", address: "55 Mill St, Toronto, ON",
              latitude: 43.6503, longitude: -79.3596),
        Place(name: "High Park", address: "1873 Bloor St W, Toronto, ON",
              latitude: 43.6465, longitude: -79.4637),
    ]

    @MainActor private static var loads: [Provider: Int] = [:]

    @MainActor static func page(for provider: Provider) -> String {
        let load = loads[provider, default: 0]
        loads[provider] = load + 1
        if provider == .lyft, isSignedOut { return signInPage }
        let shift = [0, -110, 85, -240][load % 4] * (provider == .uber ? 1 : -1)
        return provider == .uber ? uber(shift: shift) : lyft(shift: shift)
    }

    static let signInPage = "<h1>What's your number?</h1><input type='tel'><button>Next</button>"

    static func uber(shift: Int = 0) -> String {
        """
        <ul id="list"></ul><p>Save $5 with Uber One</p><div>Uber Cash <b>$20.00</b></div>
        <script>setTimeout(() => { document.getElementById("list").innerHTML = `
          <li><div><p>UberX</p><p>3 mins away · 9:41 PM</p></div>
            <div><span>\(price(5264 + shift))</span> <span style="text-decoration: line-through">CA$61.20</span></div></li>
          <li><p>Comfort</p><p>5 mins away</p><p>\(price(6410 + shift))</p></li>
          <li><p>UberXL</p><p>6 mins away</p><p>\(price(7835 + shift))</p></li>
          <li><p>Wait &amp; Save</p><p>12 mins away</p><p>\(price(4790 + shift))</p></li>
          <li><p>Black</p><p>8 mins away</p><p>\(price(11240 + shift))</p></li>`; }, 1500);</script>
        """
    }

    static func lyft(shift: Int = 0) -> String {
        """
        <div id="list"></div>
        <script>setTimeout(() => { document.getElementById("list").innerHTML = `
          <div role="button"><h3>Lyft</h3><span>5 min</span>
            <div><span>$</span><span>\((4872 + shift) / 100)</span><span>.\(String(format: "%02d", (4872 + shift) % 100))</span></div></div>
          <div role="button"><h3>Extra Comfort</h3><span>7 min</span><div>\(price(6655 + shift))</div></div>
          <div role="button"><h3>XL</h3><span>9 min</span><div>\(price(7490 + shift))</div></div>
          <div role="button"><h3>Wait &amp; Save</h3><span>14 min</span><div>\(price(4415 + shift))</div></div>`; }, 2600);</script>
        """
    }

    private static func price(_ cents: Int) -> String { "CA" + Fare.format(cents) }
}
#endif
