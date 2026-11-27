import XCTest

/// The flight sheet: its landing time can be previewed in the list.
final class FlightTests: XCTestCase {
    override func setUp() {
        super.setUp()
        TestLaunch.settle()
    }

    func testPreviewArrival() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system", "-demoCities", "local,new_york,london,tokyo",
                               "-demoFlight", "tokyo,london,750", "-demoShowFlight", "YES"]
        app.launch()

        let preview = app.buttons["Preview Arrival"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 3), "no arrival section")
        XCTAssertTrue(preview.isEnabled, "a landing 13.5 hours away is within the preview's reach")
        preview.tap()

        // Back in the list, previewing the landing: the flight row is there and so is Now.
        XCTAssertTrue(app.buttons["Back to Now"].waitForExistence(timeout: 3), "the list is not previewing")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tokyo' AND label CONTAINS 'London'")).firstMatch.exists,
                      "no flight row above the list")
        app.buttons["Back to Now"].tap()
    }
}
