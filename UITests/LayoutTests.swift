import XCTest

/// The wide layout: on its side an iPhone shows the list beside the overview pane, so the
/// scrubber does not cover the list.
final class LayoutTests: XCTestCase {
    override func setUp() {
        super.setUp()
        TestLaunch.settle()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testLandscapeShowsListBesideOverview() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system", "-demoScrubMinutes", "195",
                               "-demoCities", "local,new_york,london,tokyo,sydney,paris"]
        app.launch()
        shoot("layout-portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        shoot("layout-landscape")
        // The list is lazy, so look at a row near its top.
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'New York'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3), "no list on its side")
        let scrubber = app.sliders["scrubber"]
        XCTAssertTrue(scrubber.exists, "no scrubber on its side")
        // Side by side: the scrubber starts where the list ends.
        if row.exists, scrubber.exists {
            XCTAssertGreaterThanOrEqual(scrubber.frame.minX, row.frame.maxX - 1, "the scrubber overlaps the list")
        }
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
