import XCTest

/// Drives the Tasks tab like a person would, on an empty throwaway store.
final class TaskFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testCreateCompleteAndDeleteTask() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tasks", "-inMemory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))

        // Create
        app.buttons["Add task"].tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Buy milk")
        app.buttons["Save"].tap()

        let row = app.buttons["Buy milk"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "new task should appear in the list")
        XCTAssertTrue(header(app, "No date · 1").exists)

        // Complete, then it moves to Completed
        app.buttons["Complete Buy milk"].tap()
        XCTAssertTrue(app.buttons["Mark Buy milk not done"].waitForExistence(timeout: 5))
        XCTAssertTrue(header(app, "Completed · 1").waitForExistence(timeout: 5))

        // Edit: add a subtask and a high priority
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        app.buttons["High"].tap()
        let addSubtask = app.buttons["Add subtask"]
        for _ in 0..<4 where !(addSubtask.exists && addSubtask.isHittable) { app.swipeUp() }
        addSubtask.tap()
        app.typeText("Check the date")
        app.buttons["Save"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let summary = row.value as? String ?? ""
        XCTAssertTrue(summary.contains("0 of 1 subtasks"), "row summary was: \(summary)")

        // Delete with a swipe
        row.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCreateCategoryFromTaskEditor() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tasks", "-inMemory"]
        app.launch()

        app.buttons["Add task"].tap()
        app.buttons["Manage categories"].tap()
        XCTAssertTrue(app.navigationBars["Categories"].waitForExistence(timeout: 5))
        app.buttons["Add category"].tap()
        let name = app.textFields["category.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Study")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Study"].waitForExistence(timeout: 5))
    }

    /// List section headers are shown uppercased, so match ignoring case.
    @MainActor
    private func header(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
    }
}
