import XCTest

enum TestLaunch {
    private static var settled = false

    /// Call before the first launch of every test. Installing the build ends a Live Activity left
    /// by an earlier run, and the system then starts the app in the background to tell it so. The
    /// first `launch()` of the run would only bring that process to the front, without the test's
    /// arguments. Starting and ending the app once, before the first test, clears that.
    static func settle() {
        guard !settled else { return }
        settled = true
        let app = XCUIApplication()
        app.launch()
        app.terminate()
    }
}
