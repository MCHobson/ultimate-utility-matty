import XCTest

final class ReminderInsightsFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A reminder is chosen in the Due section and kept on save. (Test stores
    /// never schedule or ask for permission.)
    @MainActor
    func testReminderChoiceIsSaved() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tasks", "-inMemory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))
        app.buttons["Add task"].tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Pay rent")
        let dueToggle = app.switches["Due date"].firstMatch
        XCTAssertTrue(dueToggle.waitForExistence(timeout: 10))
        dueToggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()

        let reminder = app.buttons["task.reminder"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 10))
        reminder.tap()
        let onTheDay = app.buttons["On the day"].firstMatch
        XCTAssertTrue(onTheDay.waitForExistence(timeout: 10))
        onTheDay.tap()
        app.navigationBars["New task"].buttons["Save"].tap()

        let row = app.buttons["Pay rent"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        let saved = app.buttons["task.reminder"]
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertTrue((saved.label + " " + (saved.value as? String ?? "")).contains("On the day"), "picker: \(saved.label) \(saved.value ?? "")")
    }

    @MainActor
    func testInsightsShowMetricsAndSwitchRange() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "insights", "-demoData"]
        app.launch()

        let completed = app.descendants(matching: .any)["metric.Completed"]
        XCTAssertTrue(completed.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["metric.Focus time"].exists)
        app.buttons["Last 30 days"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Last 30 days")).firstMatch
            .waitForExistence(timeout: 10), "section header follows the range")
    }
}
