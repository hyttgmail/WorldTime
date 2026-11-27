import XCTest

/// Adding a town that is not in the built-in catalog, through the Apple Maps section of the picker.
/// Needs a network connection; skipped when Apple Maps does not answer. The town is one in China
/// on purpose: on a network in mainland China Apple Maps finds no place abroad.
final class PlaceSearchTests: XCTestCase {
    override func setUp() {
        super.setUp()
        TestLaunch.settle()
    }

    func testAddPlaceFromMapSearch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system", "-demoCities", "local,tokyo"]
        app.launch()
        app.buttons["Add City"].firstMatch.tap()

        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3), "no search field")
        field.tap()
        field.typeText("Lhasa")

        let place = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lhasa'")).firstMatch
        guard place.waitForExistence(timeout: 12) else {
            shoot("place-none")
            throw XCTSkip("Apple Maps returned nothing for the query")
        }
        shoot("place-results")
        place.tap()
        // While the search field is active it takes the bar: leave the search to reach Done.
        if !app.buttons["Done"].exists {
            for name in ["Close", "Cancel"] where app.buttons[name].exists {
                app.buttons[name].firstMatch.tap()
                break
            }
        }
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 3), "no Done button after leaving the search")
        app.buttons["Done"].firstMatch.tap()

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Lhasa'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3), "the place is not in the list")
        shoot("place-in-list")
    }

    private func shoot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["SHOT_DIR"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        } else {
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
