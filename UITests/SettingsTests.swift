import XCTest

/// Changes settings through the interface. Screenshots go to `SHOT_DIR` when the test run sets
/// it (`TEST_RUNNER_SHOT_DIR=<folder> xcodebuild test …`), otherwise into the test report.
final class SettingsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        TestLaunch.settle()
    }

    /// Dark, then back to System, in one session: the sheet and the list behind it must both
    /// return to the system appearance.
    func testAppearanceReturnsToSystem() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoAppearance", "system"]
        app.launch()
        app.buttons["More"].firstMatch.tap()
        app.buttons["Settings"].firstMatch.tap()

        choose("Dark", for: "Appearance", in: app)
        shoot("appearance-dark")
        choose("System", for: "Appearance", in: app)
        shoot("appearance-system")

        app.buttons["Done"].firstMatch.tap()
        sleep(1)
        shoot("appearance-system-list")
    }

    /// 24-hour, then 12-hour, without relaunching: every time in the list must follow at once,
    /// the large clock and the scrubber's one-piece time alike.
    func testTimeFormatAppliesAtOnce() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demoHourCycle", "system", "-demoScrubMinutes", "195"]
        app.launch()
        for (option, name) in [("24-Hour", "time-24"), ("12-Hour", "time-12")] {
            app.buttons["More"].firstMatch.tap()
            app.buttons["Settings"].firstMatch.tap()
            choose(option, for: "Time Format", in: app)
            app.buttons["Done"].firstMatch.tap()
            sleep(1)
            shoot(name)
        }
    }

    private func choose(_ option: String, for picker: String, in app: XCUIApplication) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", picker)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 4), "no \(picker) picker")
        row.tap()
        let item = app.buttons[option].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 4), "no \(option) option")
        item.tap()
        sleep(1)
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
