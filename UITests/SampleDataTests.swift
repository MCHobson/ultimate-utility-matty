import XCTest

/// "Load sample data" adds the demo goals and tasks; "Remove sample data"
/// takes them away again and leaves the user's own task alone.
final class SampleDataTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLoadAndRemoveKeepsOwnTasks() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tasks", "-inMemory"]
        app.launch()

        // One task of the user's own first.
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        app.buttons["Add task"].tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("My own task")
        app.navigationBars["New task"].buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Complete My own task"].waitForExistence(timeout: 10))

        app.tabBars.buttons["Today"].tap()
        let load = app.buttons["sample.load"]
        XCTAssertTrue(load.waitForExistence(timeout: 10))
        load.tap()
        XCTAssertTrue(app.buttons["sample.remove"].waitForExistence(timeout: 10))

        app.tabBars.buttons["Goals"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lose 30 lbs")).firstMatch
            .waitForExistence(timeout: 10))

        app.tabBars.buttons["Today"].tap()
        let remove = app.buttons["sample.remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        let ready = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: remove)
        wait(for: [ready], timeout: 10)
        remove.tap()
        // The confirmation's button has the same label as the list row.
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@",
                                                       "Remove sample data", "sample.remove")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "confirmation shown")
        confirm.tap()
        XCTAssertTrue(app.buttons["sample.load"].waitForExistence(timeout: 10))

        app.tabBars.buttons["Goals"].tap()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lose 30 lbs")).firstMatch
            .waitForExistence(timeout: 3))
        app.tabBars.buttons["Tasks"].tap()
        XCTAssertTrue(app.buttons["Complete My own task"].waitForExistence(timeout: 10), "own task kept")
        XCTAssertFalse(app.buttons["Complete Watch module 4"].exists, "sample tasks removed")
    }
}
