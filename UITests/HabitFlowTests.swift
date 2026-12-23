import XCTest

final class HabitFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Demo data has two habits, one almost there, one paused, and one task that
    /// repeats after completion (not eligible, so not listed).
    @MainActor
    func testHabitsTabSectionsAndPause() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "habits", "-demoData"]
        app.launch()

        XCTAssertTrue(header(app, "Habits · 2").waitForExistence(timeout: 10))
        XCTAssertTrue(header(app, "Almost there · 1").exists)
        XCTAssertTrue(header(app, "Paused · 1").exists)
        XCTAssertFalse(row(app, "Water plants").exists, "after-completion tasks can't earn a badge")

        let gym = row(app, "Gym")
        XCTAssertTrue(gym.exists)
        gym.swipeLeft()
        app.buttons["Pause"].firstMatch.tap()
        XCTAssertTrue(header(app, "Paused · 2").waitForExistence(timeout: 10))
    }

    /// A new daily task: completing it logs today and keeps the task; tapping
    /// again undoes it.
    @MainActor
    func testRepeatingTaskCompletesAndUndoes() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tasks", "-inMemory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        app.buttons["Add task"].tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Stretch")
        let repeatPicker = app.buttons["repeat.frequency"]
        for _ in 0..<4 where !repeatPicker.isHittable { app.swipeUp() }
        repeatPicker.tap()
        app.buttons["Daily"].firstMatch.tap()
        app.navigationBars["New task"].buttons["Save"].tap()

        let complete = app.buttons["Complete Stretch"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10))
        complete.tap()
        let undo = app.buttons["Mark Stretch not done"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10), "a repeating task stays, checked for today")
        let openRow = app.buttons["Stretch"].firstMatch
        XCTAssertTrue((openRow.value as? String ?? "").contains("Done today"), "value: \(openRow.value ?? "")")

        undo.tap()
        XCTAssertTrue(app.buttons["Complete Stretch"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func header(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }
}
