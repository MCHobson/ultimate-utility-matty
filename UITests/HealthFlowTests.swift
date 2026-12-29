import XCTest

final class HealthFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Tracker → Health box → page; a metric opens its history in a sheet.
    @MainActor
    func testHealthPageAndHistory() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tracker", "-demoData"]
        app.launch()
        let box = app.buttons["tracker.health"]
        app.scrollTo(box, attempts: 12)
        XCTAssertTrue((box.value as? String ?? "").contains("204.8 lbs"), "box: \(box.value ?? "")")
        box.tap()
        XCTAssertTrue(app.navigationBars["Health"].waitForExistence(timeout: 10))

        let weight = app.buttons["health.weight"]
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        XCTAssertTrue(weight.label.contains("204.8 lbs"), "row: \(weight.label)")
        let steps = app.buttons["health.steps"]
        XCTAssertTrue(steps.label.contains("7-day avg"), "row: \(steps.label)")
        steps.tap()
        XCTAssertTrue(app.navigationBars["Steps"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["8 DAYS"].exists || app.staticTexts["8 days"].exists)
        app.navigationBars["Steps"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Health"].waitForExistence(timeout: 10))

        // Workouts: the row sums this week; the sheet lists each one.
        let workouts = app.buttons["health.workouts"]
        XCTAssertTrue(workouts.waitForExistence(timeout: 5))
        XCTAssertTrue(workouts.label.contains("This week"), "row: \(workouts.label)")
        workouts.tap()
        XCTAssertTrue(app.navigationBars["Workouts"].waitForExistence(timeout: 10))
        let row = app.descendants(matching: .any).matching(identifier: "workout.row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("Running"), "row: \(row.label)")
        app.navigationBars["Workouts"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Health"].waitForExistence(timeout: 10))
        app.navigationBars["Health"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Tracker"].waitForExistence(timeout: 10), "one back tap to the tab")
    }

    /// Saving Shortcuts-shaped text twice keeps one value per day.
    @MainActor
    func testSaveHealthDataSelfTest() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "health", "-inMemory", "-healthSelfTest"]
        app.launch()
        let result = app.staticTexts["health.selftest"]
        XCTAssertTrue(result.waitForExistence(timeout: 15))
        XCTAssertTrue(result.label.hasPrefix("Health check passed"), result.label)
        XCTAssertTrue(result.label.hasSuffix("Workouts OK."), result.label)
        XCTAssertTrue(app.buttons["health.restingEnergy"].waitForExistence(timeout: 5))
    }

    /// A goal set to track Health weight takes its value from Health, and
    /// shows its category.
    @MainActor
    func testGoalTracksHealthWithCategory() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tracker", "-demoData"]
        app.launch()
        let goal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lose 30 lbs")).firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        goal.tap()
        app.navigationBars["Lose 30 lbs"].buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit goal"].waitForExistence(timeout: 10))

        let health = app.buttons["goal.health"]
        app.scrollTo(health)
        health.tap()
        let weightOption = app.buttons["Weight"].firstMatch
        XCTAssertTrue(weightOption.waitForExistence(timeout: 5))
        weightOption.tap()
        let grace = app.textFields["goal.grace"]
        XCTAssertEqual(grace.value as? String, "3")
        app.navigationBars["Edit goal"].buttons["Save"].tap()

        let overview = app.descendants(matching: .any)["goal.overview"]
        XCTAssertTrue(overview.waitForExistence(timeout: 10))
        XCTAssertTrue(overview.label.contains("from Health: Weight"), "overview: \(overview.label)")
        XCTAssertTrue(overview.label.contains("Health"), "category shows: \(overview.label)")
        XCTAssertTrue(overview.label.contains("204.8"), "latest Health weight counts: \(overview.label)")
        let value = app.descendants(matching: .any)["goal.healthValue"].firstMatch
        app.scrollTo(value)
        XCTAssertTrue(value.exists)
    }

    /// The demo "Run 100 km" goal adds up running distance from workouts.
    @MainActor
    func testGoalAddsUpWorkoutDistance() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tracker", "-demoData"]
        app.launch()
        let goal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Run 100 km")).firstMatch
        app.scrollTo(goal, attempts: 12)
        goal.tap()
        let header = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "from Health: Running, distance")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        // 6.1 + 7.3 + 5.4 + 9.0 + 5.0 + 6.8 + 4.2 = 43.8 km of running (no cycling).
        let progress = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "43.8")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5), "running distance should be 43.8")
    }
}
