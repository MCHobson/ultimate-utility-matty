import XCTest

/// Start and stop a timer from the task list, then log time by hand.
final class TimerFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTimerAndManualEntry() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tasks", "-inMemory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        app.buttons["Add task"].tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Read chapter")
        app.buttons["Save"].tap()

        // Swipe right to start the timer; the bar appears on every tab.
        let row = app.buttons["Read chapter"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeRight()
        app.buttons["Start timer"].firstMatch.tap()
        let stop = app.buttons["timer.stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10), "timer bar should appear")
        app.tabBars.buttons["Goals"].tap()
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "timer bar shows on other tabs too")
        app.tabBars.buttons["Tasks"].tap()

        stop.tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 10), "timer bar should go away")

        // The task now has one entry; log 30 more minutes by hand.
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 10))
        let logTime = app.buttons["Log time"]
        for _ in 0..<4 where !logTime.isHittable { app.swipeUp() }
        logTime.tap()
        XCTAssertTrue(app.navigationBars["Log time"].waitForExistence(timeout: 10))
        app.buttons["30m"].tap()
        app.navigationBars["Log time"].buttons["Save"].tap()

        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 10))
        let total = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Total logged' AND (label CONTAINS '30m' OR value CONTAINS '30m')"))
            .firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 10), "total should include the 30 minutes")
    }
}
