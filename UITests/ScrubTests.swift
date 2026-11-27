import XCTest

/// The in-app preview: step buttons, the shared preview the widgets read, and coming back to it.
final class ScrubTests: XCTestCase {
    override func setUp() {
        super.setUp()
        TestLaunch.settle()
    }

    /// Two +3h steps, a −1h step, then leave and return: the preview is still there, because it
    /// was written to the shared defaults (the same value a Home Screen widget shows).
    func testStepButtonsAndReturn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system"]
        app.launch()
        if app.buttons["Back to Now"].waitForExistence(timeout: 1) { app.buttons["Back to Now"].tap() }

        app.buttons["step180"].tap()
        app.buttons["step180"].tap()
        app.buttons["step-60"].tap()
        XCTAssertTrue(app.buttons["Back to Now"].waitForExistence(timeout: 2), "no preview after stepping")
        sleep(1)   // the write waits for a pause
        shoot("scrub-stepped")

        XCUIDevice.shared.press(.home)
        sleep(1)
        app.activate()
        XCTAssertTrue(app.buttons["Back to Now"].waitForExistence(timeout: 3), "preview lost on return")
        shoot("scrub-returned")

        app.buttons["Back to Now"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["Back to Now"].exists, "Now button still shown in live time")
    }

    /// Tapping a row makes its city the anchor: the scrubber's summary is then read on that
    /// city's clock; tapping it again goes back to local time.
    func testRowTapSetsAnchor() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system", "-demoScrubMinutes", "195", "-demoCities", "local,new_york,london,tokyo"]
        app.launch()
        let tokyo = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tokyo'")).firstMatch
        XCTAssertTrue(tokyo.waitForExistence(timeout: 3), "no Tokyo row")
        func summary(_ prefix: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        }
        if !summary("Local Time ").exists { tokyo.tap() }   // an anchor left by an earlier run

        tokyo.tap()
        XCTAssertTrue(summary("Tokyo ").waitForExistence(timeout: 2), "summary does not follow the anchor")
        shoot("anchor-tokyo")
        tokyo.tap()
        XCTAssertTrue(summary("Local Time ").waitForExistence(timeout: 2), "anchor not cleared by a second tap")
    }

    /// The menu command jumps the preview to the best hour of the coming day and says why.
    func testBestMeetingTime() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system", "-demoCities", "local,new_york,london,tokyo"]
        app.launch()
        app.buttons["More"].firstMatch.tap()
        app.buttons["Best Meeting Time"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Best overlap of working hours"].waitForExistence(timeout: 2), "no notice")
        shoot("meeting-notice")
        sleep(4)   // the notice gives way to the usual summary
        shoot("meeting")
        if app.buttons["Back to Now"].exists { app.buttons["Back to Now"].tap() }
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
