#if DEBUG
import UIKit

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

    @MainActor private static var loads = 0

    @MainActor static func uberPage() -> String {
        defer { loads += 1 }
        return isSignedOut ? signInPage : uber(shift: [0, -110, 85, -480][loads % 4])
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

    /// A drawing of a ride list, laid out like a phone screenshot, for the text reader to work on.
    @MainActor static func lyftScreen() -> CGImage {
        rideScreen([("Lyft", "$48.72", "5 min"), ("Wait & Save", "$44.15", "14 min"),
                    ("Extra Comfort", "$66.55", "7 min"), ("XL", "$74.90", "9 min")], button: "Select Lyft")
    }

    @MainActor static func uberScreen(standard: String = "$52.64") -> CGImage {
        rideScreen([("UberX", standard, "3 min"), ("Wait & Save", "$47.90", "12 min"),
                    ("Comfort", "$64.10", "5 min"), ("UberXL", "$78.35", "6 min")], button: "Choose UberX")
    }

    @MainActor private static func rideScreen(_ rows: [(String, String, String)], button: String) -> CGImage {
        let size = CGSize(width: 393, height: 852)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            func draw(_ text: String, _ x: CGFloat, _ y: CGFloat, _ points: CGFloat = 17, _ color: UIColor = .black) {
                (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
                    .font: UIFont.systemFont(ofSize: points, weight: .semibold), .foregroundColor: color,
                ])
            }
            draw("9:41", 40, 20)
            draw("20% off your next 2 rides", 24, 340, 15)
            for (index, row) in rows.enumerated() {
                let y = 400 + CGFloat(index) * 84
                draw(row.0, 96, y)
                draw(row.2, 96, y + 24, 14, .darkGray)
                draw(row.1, 310, y)
            }
            draw("$99.10", 316, 424, 14, .gray) // The price before a promo.
            draw(button, 150, 770)
        }.cgImage!
    }

    private static func price(_ cents: Int) -> String { "CA" + Fare.format(cents) }
}
#endif
