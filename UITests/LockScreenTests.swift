import XCTest

/// The Live Activity on the Lock Screen: live time, a preview from its own buttons, and live time
/// again once the preview has run out. Screenshots go to `SHOT_DIR` when the run sets it.
final class LockScreenTests: XCTestCase {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// With the app in the background the Live Activity sits in the Dynamic Island.
    func testDynamicIsland() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoLiveActivity", "YES", "-demoCities", "local,new_york,london,tokyo,sydney",
                               "-demoHourCycle", "system", "-demoAccent", "orange"]
        // Twice, for the reason given in the test below.
        app.launch()
        app.terminate()
        app.launch()
        sleep(3)
        XCUIDevice.shared.press(.home)
        sleep(3)
        shoot("activity-island")
    }

    func testLiveActivityOnLockScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoLiveActivity", "YES", "-demoCities", "local,new_york,london,tokyo,sydney",
                               "-demoHourCycle", "system", "-demoAccent", "orange", "-demoActivityPreviewSeconds", "20"]
        // Installing the build ends a Live Activity left by an earlier run, and the system starts
        // the app in the background to tell it so. Launching then only brings that process, which
        // has none of these arguments, to the front: launch, end it, and launch again.
        app.launch()
        app.terminate()
        app.launch()
        sleep(3)

        // XCUIDevice has no public lock API; the side button is reachable by selector name.
        let lock = NSSelectorFromString("pressLockButton")
        guard XCUIDevice.shared.responds(to: lock) else { throw XCTSkip("XCUIDevice cannot press the lock button") }
        XCUIDevice.shared.perform(lock)
        sleep(2)
        XCUIDevice.shared.perform(lock)   // wake: the Lock Screen
        sleep(2)
        // Asked once per install, under the first Live Activity.
        let allow = springboard.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        sleep(1)
        shoot("activity-live")

        let later = springboard.buttons["Later"].firstMatch
        guard later.waitForExistence(timeout: 8) else {
            throw XCTSkip("the Live Activity's buttons are not in SpringBoard's tree")
        }
        later.tap()
        sleep(1)
        later.tap()
        sleep(2)
        let now = springboard.buttons["Now"].firstMatch
        XCTAssertTrue(now.waitForExistence(timeout: 3), "no preview after stepping on the Lock Screen")
        shoot("activity-preview")

        // The preview lasts 20 seconds in this run, but the system marks an activity stale no
        // sooner than two minutes after its update (seen in liveactivitiesd's log), and with a
        // task that does not wake the device: the redraw to live time follows that.
        XCTAssertTrue(now.waitForNonExistence(timeout: 170), "the preview outlived its expiry")
        shoot("activity-expired")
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
