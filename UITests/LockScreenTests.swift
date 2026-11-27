import XCTest

/// Leaves the simulator on its Lock Screen with the Live Activity showing, so it can be
/// screenshotted from outside over time (`xcrun simctl io <device> screenshot`).
final class LockScreenTests: XCTestCase {
    func testShowLiveActivityOnLockScreen() throws {
        let app = XCUIApplication()
        app.launch()
        sleep(2)
        app.buttons["Live Activity Probe"].tap()
        sleep(3)

        // XCUIDevice has no public lock API; the side button is reachable by selector name.
        let lock = NSSelectorFromString("pressLockButton")
        guard XCUIDevice.shared.responds(to: lock) else { throw XCTSkip("XCUIDevice cannot press the lock button") }
        XCUIDevice.shared.perform(lock)
        sleep(2)
        XCUIDevice.shared.perform(lock)   // wake: the Lock Screen
        sleep(2)

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }
}
