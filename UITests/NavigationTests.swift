import XCTest

/// The tab layout (Today · Tracker · Notes · TBD · TBD) and the one-level
/// rule: Habits and Insights open from boxes with one back tap, and a
/// milestone opens as a pop-up sheet.
final class NavigationTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTabsBoxesAndSheets() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tracker", "-demoData"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Tracker"].waitForExistence(timeout: 10))

        let tabs = app.tabBars.buttons
        XCTAssertEqual(tabs.count, 5)
        XCTAssertTrue(tabs["Today"].exists && tabs["Notes"].exists)
        XCTAssertEqual(tabs.matching(NSPredicate(format: "label == %@", "TBD")).count, 2, "two TBD placeholders")

        // Goals and tasks on one screen.
        XCTAssertTrue(app.buttons["Get AWS certified"].firstMatch.exists, "goals listed")
        let practice = app.buttons["Submit practice test A"].firstMatch
        app.scrollTo(practice)
        XCTAssertTrue(practice.exists, "tasks listed")

        // Habits box: one level, one back tap.
        let habits = app.buttons["tracker.habits"]
        app.scrollTo(habits, attempts: 10)
        habits.tap()
        XCTAssertTrue(app.navigationBars["Habits"].waitForExistence(timeout: 10))
        app.navigationBars["Habits"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Tracker"].waitForExistence(timeout: 10))

        // Insights box, likewise.
        let insights = app.buttons["tracker.insights"]
        app.scrollTo(insights, attempts: 10)
        insights.tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 10))
        app.navigationBars["Insights"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Tracker"].waitForExistence(timeout: 10))

        // Goal → milestone opens as a sheet; Done closes it back to the goal.
        app.terminate()
        app.launch()
        app.buttons["Get AWS certified"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Get AWS certified"].waitForExistence(timeout: 10))
        let milestone = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Finish the course'")).firstMatch
        app.scrollTo(milestone)
        milestone.tap()
        XCTAssertTrue(app.navigationBars["Finish the course"].waitForExistence(timeout: 10))
        app.navigationBars["Finish the course"].buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Get AWS certified"].waitForExistence(timeout: 10))

        // Notes is a placeholder for now.
        tabs["Notes"].tap()
        XCTAssertTrue(app.navigationBars["Notes"].waitForExistence(timeout: 10))
    }
}
