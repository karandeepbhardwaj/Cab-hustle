import XCTest

@MainActor
final class HuntUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String] = [], seenIntro: Bool = true, lyftReady: Bool = true, fixedMode: String? = "auto") {
        app.launchArguments = ["-fixtures", "-hasSeenIntro", seenIntro ? "YES" : "NO",
                               "-lyftShortcutReady", lyftReady ? "YES" : "NO"]
        // Launch arguments outrank saved settings, so leave this out to test the switch itself.
        if let fixedMode { app.launchArguments += ["-mode", fixedMode] }
        app.launchArguments += arguments
        app.launch()
    }

    private func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
    }

    /// Average gap between the strongest and weakest colour channel down the left edge, 0 to 1.
    private func edgeColourfulness() -> Double {
        guard let image = XCUIScreen.main.screenshot().image.cgImage,
              let strip = image.cropping(to: CGRect(x: 2, y: image.height / 4, width: 4, height: image.height / 2)) else { return 0 }
        let rows = 32
        var pixels = [UInt8](repeating: 0, count: rows * 4)
        let context = CGContext(data: &pixels, width: 1, height: rows, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.draw(strip, in: CGRect(x: 0, y: 0, width: 1, height: rows))
        let gaps = (0..<rows).map { row -> Double in
            let rgb = pixels[(row * 4)..<(row * 4 + 3)]
            return Double(rgb.max()! - rgb.min()!) / 255
        }
        return gaps.reduce(0, +) / Double(rows)
    }

    private func startHunt() {
        app.buttons.containing(.staticText, identifier: "Toronto Pearson Airport").firstMatch.tap()
        let compare = app.buttons["Compare fares"]
        XCTAssertTrue(compare.isEnabled)
        sleep(3) // Let the map settle for the screenshot.
        snap("2-trip")
        compare.tap()
    }

    func testIntro() {
        launch(seenIntro: false, lyftReady: false)
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 20))
        sleep(1)
        snap("0-intro")
    }

    func testComparesThenWatches() {
        launch()
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 20))
        sleep(2)
        snap("1-plan")
        startHunt()
        XCTAssertTrue(app.staticTexts["Checking both"].waitForExistence(timeout: 5))
        // The glow is the only colourful thing at the edge: the map behind it is nearly grey.
        var glow = edgeColourfulness()
        for _ in 0..<8 where glow < 0.25 { glow = edgeColourfulness() }
        snap("3-hunting")
        XCTAssertGreaterThan(glow, 0.25, "The aurora isn't showing")

        let headline = app.staticTexts["headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 40))
        XCTAssertEqual(headline.label, "Lyft saves you $3.92")
        XCTAssertEqual(app.buttons["book"].label, "Book Lyft · $48.72")
        sleep(1)
        snap("4-results")

        app.buttons["Watch Uber"].tap()
        // The second stand-in Uber page is $1.10 cheaper. Watching leaves Lyft alone.
        let changed = NSPredicate(format: "label == %@", "Lyft saves you $2.82")
        expectation(for: changed, evaluatedWith: headline)
        waitForExpectations(timeout: 60)
        sleep(14)
        snap("5-watching")
        app.buttons["Stop"].tap()
        XCTAssertTrue(app.buttons["Watch Uber"].waitForExistence(timeout: 5))
        app.buttons["New trip"].tap()
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 5))
    }

    func testSignedOutUberOffersSignIn() {
        launch(["-fixtures-signed-out"])
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 20))
        startHunt()
        let headline = app.staticTexts["headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 40))
        XCTAssertEqual(headline.label, "Only Lyft so far")
        app.buttons["fare-uber"].tap()
        XCTAssertTrue(app.navigationBars["Uber"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(headline.waitForExistence(timeout: 10))
    }

    func testLyftSetup() {
        launch(lyftReady: false)
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 20))
        startHunt()
        let headline = app.staticTexts["headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 40))
        XCTAssertEqual(headline.label, "Only Uber so far")
        snap("6-lyft-missing")
        app.buttons["fare-lyft"].tap()
        XCTAssertTrue(app.buttons["Open Shortcuts"].waitForExistence(timeout: 10))
        sleep(1)
        snap("7-lyft-setup")
    }

    func testLiveMode() {
        launch(fixedMode: nil)
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 20))
        app.buttons.containing(.staticText, identifier: "Toronto Pearson Airport").firstMatch.tap()
        app.buttons["Live"].tap()
        XCTAssertTrue(app.staticTexts["Watches while you flip between apps"].waitForExistence(timeout: 5))
        snap("9-live-plan")
        app.buttons["Compare fares"].tap()
        XCTAssertTrue(app.staticTexts["Go live"].waitForExistence(timeout: 5))
        snap("10-live-start")
        let headline = app.staticTexts["headline"]
        func openUber() { app.descendants(matching: .any)["fare-uber"].firstMatch.tap() }
        func waitFor(_ text: String) {
            expectation(for: NSPredicate(format: "label == %@", text), evaluatedWith: headline)
            waitForExpectations(timeout: 60)
        }
        openUber()
        waitFor("Now check Lyft")
        snap("11-live-one")
        app.buttons["Open Lyft"].tap()
        waitFor("Lyft saves you $3.92")
        openUber() // It has dropped since.
        waitFor("Uber saves you $2.52")
        sleep(1)
        snap("12-live-verdict")
        app.buttons["End live"].tap()
        let returned = app.staticTexts["Where to?"].waitForExistence(timeout: 20)
        snap("13-live-closed")
        XCTAssertTrue(returned)
    }

    func testSearchOpens() {
        launch()
        XCTAssertTrue(app.buttons["destination"].waitForExistence(timeout: 30))
        sleep(2)
        app.buttons["destination"].tap()
        XCTAssertTrue(app.textFields["Address or place"].waitForExistence(timeout: 10))
        sleep(1)
        snap("8-search")
    }
}
