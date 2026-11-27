import XCTest

/// Changes settings through the interface. Screenshots go to `SHOT_DIR` when the test run sets
/// it (`TEST_RUNNER_SHOT_DIR=<folder> xcodebuild test …`), otherwise into the test report.
final class SettingsTests: XCTestCase {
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
