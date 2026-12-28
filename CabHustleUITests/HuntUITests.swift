import XCTest

@MainActor
final class HuntUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String] = [], seenIntro: Bool = true) {
        app.launchArguments = ["-fixtures", "-hasSeenIntro", seenIntro ? "YES" : "NO"] + arguments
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

    private func startHunt() {
        app.buttons.containing(.staticText, identifier: "Toronto Pearson Airport").firstMatch.tap()
        let compare = app.buttons["Compare fares"]
        XCTAssertTrue(compare.isEnabled)
        sleep(3) // Let the map settle for the screenshot.
        snap("2-trip")
        compare.tap()
    }

    func testIntro() {
        launch(seenIntro: false)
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
        usleep(900_000)
        snap("3-hunting")

        let headline = app.staticTexts["headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 40))
        XCTAssertEqual(headline.label, "Lyft saves you $3.92")
        XCTAssertEqual(app.buttons["book"].label, "Book Lyft · $48.72")
        sleep(1)
        snap("4-results")

        app.buttons["Watch prices"].tap()
        // The second stand-in Uber page is $1.10 cheaper, Lyft's is $1.10 dearer.
        let changed = NSPredicate(format: "label == %@", "Lyft saves you $1.72")
        expectation(for: changed, evaluatedWith: headline)
        waitForExpectations(timeout: 60)
        sleep(14)
        snap("5-watching")
        app.buttons["Stop"].tap()
        XCTAssertTrue(app.buttons["Watch prices"].waitForExistence(timeout: 5))
    }

    func testSignedOutSideOffersSignIn() {
        launch(["-fixtures-signed-out"])
        XCTAssertTrue(app.staticTexts["Where to?"].waitForExistence(timeout: 20))
        startHunt()
        let headline = app.staticTexts["headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 40))
        XCTAssertEqual(headline.label, "Only Uber so far")
        snap("6-signed-out")
        app.buttons["fare-lyft"].tap()
        XCTAssertTrue(app.navigationBars["Lyft"].waitForExistence(timeout: 10))
        sleep(1)
        snap("7-sign-in")
        app.buttons["Done"].tap()
        XCTAssertTrue(headline.waitForExistence(timeout: 10))
    }

    func testSearchOpens() {
        launch()
        app.buttons["destination"].tap()
        XCTAssertTrue(app.textFields["Address or place"].waitForExistence(timeout: 10))
        sleep(1)
        snap("8-search")
    }
}
