import XCTest

/// Places the widget on the simulator Home Screen through SpringBoard and screenshots it.
/// Springboard UI differs between iOS versions, so every step logs the hierarchy when it fails.
final class WidgetPlacementTests: XCTestCase {
    override func setUp() {
        super.setUp()
        TestLaunch.settle()
    }

    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func testAddMediumWidgetToHomeScreen() throws {
        // Launch once so the system registers the widget extension.
        let app = XCUIApplication()
        app.launch()
        goHome(leaving: app)
        sleep(1)

        // Enter jiggle mode by long-pressing an empty area of the Home Screen.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 1.6)
        sleep(1)

        if let edit = firstExisting(labels(["Edit", "编辑"])) {
            edit.tap()
            sleep(1)
        }
        let addWidget = firstExisting(labels(["Add Widget", "添加小组件"]) + [springboard.buttons["Add"]])
        guard let addWidget else { return dump("no Add Widget button") }
        addWidget.tap()
        sleep(2)

        let search = springboard.searchFields.firstMatch
        if search.waitForExistence(timeout: 4) {
            search.tap()
            search.typeText("WorldTime")
            sleep(2)
        }
        let entry = firstExisting([
            springboard.cells.containing(.staticText, identifier: "WorldTime").firstMatch,
            springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'WorldTime'")).firstMatch,
            springboard.staticTexts["WorldTime"],
        ])
        guard let entry else { return dump("WorldTime not found in widget gallery") }
        entry.tap()
        sleep(2)

        // Gallery opens on the small size; swipe once for medium.
        springboard.swipeLeft()
        sleep(1)
        let confirm = firstExisting(labels([" Add Widget", "Add Widget", "添加小组件", " 添加小组件"]))
        guard let confirm else { return dump("no confirm Add Widget button") }
        confirm.tap()
        sleep(2)
        if let done = firstExisting(labels(["Done", "完成"])) { done.tap() }
        sleep(3)
        attachScreenshot("home-medium")
    }

    /// Finds the placed widget's hour buttons in the SpringBoard hierarchy, taps the third stop
    /// (+4h), screenshots, then taps "Now" to reset.
    func testTapHourOnPlacedWidget() throws {
        // Clear any system alert left on SpringBoard (e.g. a location prompt).
        if let deny = firstExisting(labels(["不允许", "Don’t Allow", "Don't Allow"]), timeout: 1) { deny.tap() }
        XCUIDevice.shared.press(.home)
        sleep(2)
        print("WIDGET_TREE_BEGIN")
        print(springboard.debugDescription)
        print("WIDGET_TREE_END")
        // The widget's buttons are not in SpringBoard's tree, so tap by offsets inside its frame.
        guard let widget = showWidgetPage() else { return dump("widget element not found") }
        let f = widget.frame
        print("WIDGET_FRAME: \(f)")
        let topLeft = widget.coordinate(withNormalizedOffset: .zero)
        // The icon frame includes the name label under the tile, so derive the tile height
        // from the medium widget's aspect ratio (338 x 158). The hour strip (22 pt tall) sits
        // on the bottom padding; tap the third stop (+4h).
        let pad: CGFloat = 12
        let tileHeight = f.width * 158 / 338
        let stopWidth = (f.width - pad * 2) / 12
        topLeft.withOffset(CGVector(dx: pad + stopWidth * 2.5, dy: tileHeight - pad - 11)).tap()
        sleep(3)
        attachScreenshot("home-medium-scrubbed")
        // "Now" capsule in the top-right corner of the scrubbed header.
        topLeft.withOffset(CGVector(dx: f.width - 34, dy: 22)).tap()
        sleep(3)
        attachScreenshot("home-medium-reset")
    }

    /// Drags the in-app time slider with a real gesture and checks the panel leaves "Now".
    func testDragScrubberInApp() throws {
        let app = XCUIApplication()
        app.launch()
        let ruler = app.descendants(matching: .any)["scrubber"]
        XCTAssertTrue(ruler.waitForExistence(timeout: 5))
        attachScreenshot("app-before-drag")
        let start = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        start.press(forDuration: 0.2, thenDragTo: end)
        sleep(1)
        attachScreenshot("app-after-drag")
        let delta = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '+'")).firstMatch
        XCTAssertTrue(delta.exists, "panel should show a +Nh offset after dragging")
        print("DRAG_DELTA_LABEL: \(delta.exists ? delta.label : "none")")
        print("SLIDER_VALUE: \(String(describing: ruler.value))")
    }

    /// Deletes the first city in the app, then checks the Home Screen widget follows the list.
    func testWidgetFollowsAppList() throws {
        let app = XCUIApplication()
        app.launch()
        let first = app.cells.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        print("FIRST_CELL_BEFORE: \(first.label)")
        first.swipeLeft()
        if let delete = firstExisting([app.buttons["删除"], app.buttons["Delete"]]) { delete.tap() }
        sleep(1)
        print("FIRST_CELL_AFTER: \(app.cells.firstMatch.label)")
        XCUIDevice.shared.press(.home)
        sleep(3)
        showWidgetPage()
        attachScreenshot("home-after-app-delete")
    }

    /// Long-presses the widget and opens Edit Widget, then dumps the configuration UI.
    /// Screenshots edit mode, then landscape, to check the layout where bars may move to a side
    /// (iPhone Duo) or the height becomes compact.
    func testEditModeAndLandscape() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["scrubber"].waitForExistence(timeout: 5))
        // The last row must scroll clear of the floating scrubber.
        for _ in 0..<4 { app.swipeUp() }
        sleep(1)
        attachScreenshot("app-scrolled-bottom")
        for _ in 0..<4 { app.swipeDown() }
        if let edit = [app.buttons["编辑"], app.buttons["Edit"]].first(where: { $0.exists }) { edit.tap() }
        sleep(1)
        attachScreenshot("app-edit-mode")
        if let done = [app.buttons["完成"], app.buttons["Done"]].first(where: { $0.exists }) { done.tap() }
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        attachScreenshot("app-landscape")
        print("APP_FRAME_LANDSCAPE: \(app.windows.firstMatch.frame)")
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    func testOpenEditWidget() throws {
        XCUIDevice.shared.press(.home)
        sleep(2)
        guard let widget = showWidgetPage() else { return dump("widget not found") }
        widget.press(forDuration: 1.2)
        sleep(1)
        guard let edit = firstExisting(labels(["编辑小组件", "Edit Widget"])) else { return dump("no Edit Widget menu") }
        edit.tap()
        sleep(2)
        attachScreenshot("edit-widget")
        print("EDIT_TREE_BEGIN")
        print(springboard.debugDescription)
        print("EDIT_TREE_END")
    }

    /// Shows the Home Screen. On the iPhone Duo simulator the Home button press does nothing, so
    /// fall back to bringing SpringBoard to the front.
    private func goHome(leaving app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        let deadline = Date().addingTimeInterval(3)
        while app.state == .runningForeground && Date() < deadline { usleep(250_000) }
        if app.state == .runningForeground {
            print("HOME_FALLBACK: activating SpringBoard")
            springboard.activate()
        }
    }

    /// The placed widget, with its Home Screen page showing. SpringBoard exposes a placed widget
    /// as an Icon with value "Widget"/"小组件", and only on the page in view. Which page that is
    /// depends on what ran before (after a lock it is the first one), so when the widget is not
    /// in view go to the first page and look through the pages from there.
    @discardableResult
    private func showWidgetPage() -> XCUIElement? {
        let widget = springboard.icons.matching(NSPredicate(format: "label == 'WorldTime' AND (value == '小组件' OR value == 'Widget')")).firstMatch
        func inView() -> Bool {
            widget.waitForExistence(timeout: 2) && widget.frame.minX >= 0 && widget.frame.maxX <= springboard.frame.width
        }
        if inView() { return widget }
        XCUIDevice.shared.press(.home)   // on the Home Screen this goes to its first page
        sleep(1)
        for _ in 0..<5 {
            if inView() { return widget }
            springboard.swipeLeft()
            sleep(1)
        }
        return nil
    }

    /// Buttons and other elements matching any of the given labels (English or Chinese SpringBoard).
    private func labels(_ names: [String]) -> [XCUIElement] {
        names.flatMap { [springboard.buttons[$0], springboard.otherElements[$0], springboard.staticTexts[$0]] }
    }

    private func firstExisting(_ elements: [XCUIElement], timeout: TimeInterval = 3) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let hit = elements.first(where: { $0.exists && $0.isHittable }) { return hit }
            usleep(250_000)
        } while Date() < deadline
        return nil
    }

    private func dump(_ reason: String) {
        print("WIDGET_PLACEMENT_FAIL: \(reason)")
        print(springboard.debugDescription)
        attachScreenshot("failure")
        XCTFail(reason)
    }

    private func attachScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
        // Also write to /tmp of the host so it can be read without xcresult tooling.
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("\(name).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
        print("WIDGET_PLACEMENT_SHOT: \(url.path)")
    }
}
