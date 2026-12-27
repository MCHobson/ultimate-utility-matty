import XCTest

/// Launches the app the way a phone does: the real on-disk database and
/// reminders switched on (every other test uses a throwaway store, where
/// reminders are off). Catches crashes that only happen on a real install.
final class RealLaunchTests: XCTestCase {
    @MainActor
    func testLaunchesWithRealStoreAndStaysOpen() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tasks"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Tracker"].waitForExistence(timeout: 15))
        // The reminder refresh runs shortly after launch; give it time.
        sleep(5)
        XCTAssertEqual(app.state, .runningForeground, "the app closed after launch")
        XCTAssertFalse(app.alerts["Your data couldn't be opened"].exists, "the on-disk database failed to open")

        // Leaving and returning re-plans reminders too.
        XCUIDevice.shared.press(.home)
        sleep(2)
        XCTAssertNotEqual(app.state, .notRunning, "the app closed on the way out")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "the app didn't come back")
        sleep(3)
        XCTAssertEqual(app.state, .runningForeground, "the app closed after returning")
    }
}
