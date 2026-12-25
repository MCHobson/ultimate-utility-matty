import XCTest

/// Builds long-term goal → milestone → task by hand and checks that
/// completing the task rolls progress all the way up.
final class GoalFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTaskCompletionRollsUpToGoal() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "goals", "-inMemory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["No goals yet"].waitForExistence(timeout: 10))

        // Long-term goal (defaults to milestone-based)
        app.buttons["Add goal"].tap()
        app.buttons["Long-term goal"].tap()
        let goalTitle = app.textFields["goal.title"]
        XCTAssertTrue(goalTitle.waitForExistence(timeout: 10))
        goalTitle.tap()
        goalTitle.typeText("Get certified")
        app.buttons["Save"].tap()

        let goalRow = app.buttons["Get certified"].firstMatch
        XCTAssertTrue(goalRow.waitForExistence(timeout: 10))
        XCTAssertTrue((goalRow.value as? String ?? "").hasPrefix("0%"), "value: \(goalRow.value ?? "")")

        // Milestone
        goalRow.tap()
        XCTAssertTrue(app.navigationBars["Get certified"].waitForExistence(timeout: 10))
        app.buttons["goal.addMilestone"].tap()
        let milestoneTitle = app.textFields["milestone.title"]
        XCTAssertTrue(milestoneTitle.waitForExistence(timeout: 10))
        milestoneTitle.tap()
        milestoneTitle.typeText("Finish course")
        app.buttons["Save"].tap()

        // Task on the milestone
        let milestoneRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Finish course'")).firstMatch
        XCTAssertTrue(milestoneRow.waitForExistence(timeout: 10))
        milestoneRow.tap()
        XCTAssertTrue(app.navigationBars["Finish course"].waitForExistence(timeout: 10))
        app.buttons["milestone.addTask"].tap()
        let taskTitle = app.textFields["task.title"]
        XCTAssertTrue(taskTitle.waitForExistence(timeout: 10))
        taskTitle.tap()
        taskTitle.typeText("Module 1")
        app.buttons["Save"].tap()

        // Complete it: the milestone auto-completes...
        let complete = app.buttons["Complete Module 1"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10))
        complete.tap()
        let overview = app.descendants(matching: .any)["milestone.overview"]
        XCTAssertTrue(overview.waitForExistence(timeout: 10))
        let completed = NSPredicate(format: "label CONTAINS 'Complete'")
        expectation(for: completed, evaluatedWith: overview)
        waitForExpectations(timeout: 5)

        // ...and the goal reaches 100%.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(goalRow.waitForExistence(timeout: 10))
        XCTAssertTrue((goalRow.value as? String ?? "").hasPrefix("100%"), "value: \(goalRow.value ?? "")")

        // The task shows up in the Tasks tab, linked to the milestone.
        app.tabBars.buttons["Tasks"].tap()
        let taskRow = app.buttons["Module 1"].firstMatch
        XCTAssertTrue(taskRow.waitForExistence(timeout: 10))
    }

    /// Weight milestones complete themselves from weigh-ins (demo: 215 → 203
    /// so far, so 210 and 205 are reached), and a new one is named from its value.
    @MainActor
    func testValueMilestones() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "goals", "-demoData"]
        app.launch()

        let goal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lose 30 lbs")).firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        goal.tap()
        let overview = app.descendants(matching: .any)["goal.overview"]
        XCTAssertTrue(overview.waitForExistence(timeout: 10))
        XCTAssertTrue(overview.label.contains("2 of 6 milestones"), "overview: \(overview.label)")
        XCTAssertTrue(overview.label.contains("next: 200 lbs"), "overview: \(overview.label)")

        let reached = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reach 210 lbs")).firstMatch
        for _ in 0..<4 where !(reached.exists && reached.isHittable) { app.swipeUp() }
        XCTAssertTrue(reached.label.contains("Reached"), "row: \(reached.label)")

        let add = app.buttons["goal.addMilestone"]
        for _ in 0..<4 where !(add.exists && add.isHittable) { app.swipeUp() }
        add.tap()
        let value = app.textFields["milestone.checkpoint"]
        XCTAssertTrue(value.waitForExistence(timeout: 10))
        value.tap()
        value.typeText("180")
        app.navigationBars["New milestone"].buttons["Save"].tap()
        let added = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reach 180 lbs")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 10), "titled from its value")
    }
}
