import XCTest

/// The in-app preview: step buttons, the shared preview the widgets read, and coming back to it.
final class ScrubTests: XCTestCase {
    /// Two +3h steps, a −1h step, then leave and return: the preview is still there, because it
    /// was written to the shared defaults (the same value a Home Screen widget shows).
    func testStepButtonsAndReturn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system"]
        app.launch()
        if app.buttons["Now"].waitForExistence(timeout: 1) { app.buttons["Now"].tap() }

        app.buttons["step180"].tap()
        app.buttons["step180"].tap()
        app.buttons["step-60"].tap()
        XCTAssertTrue(app.buttons["Now"].waitForExistence(timeout: 2), "no preview after stepping")
        sleep(1)   // the write waits for a pause
        shoot("scrub-stepped")

        XCUIDevice.shared.press(.home)
        sleep(1)
        app.activate()
        XCTAssertTrue(app.buttons["Now"].waitForExistence(timeout: 3), "preview lost on return")
        shoot("scrub-returned")

        app.buttons["Now"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["Now"].exists, "Now button still shown in live time")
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
