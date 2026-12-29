import XCTest

final class WeekAndBackupTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A task due "sometime that week" shows under This week.
    @MainActor
    func testWeekTask() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "tracker", "-inMemory"]
        app.launch()
        XCTAssertTrue(app.staticTexts["No tasks yet"].waitForExistence(timeout: 10))

        app.addNew("Task")
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Book dentist")
        let due = app.switches["Due date"].firstMatch
        due.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let week = app.buttons["Sometime that week"]
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        week.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "stays under This week")).firstMatch
            .waitForExistence(timeout: 5), "footer explains the week")
        XCTAssertFalse(app.switches["Time"].exists, "no time for a week task")
        app.navigationBars["New task"].buttons["Save"].tap()

        let header = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Tasks · This week · 1")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        let row = app.buttons["Book dentist"].firstMatch
        XCTAssertTrue((row.value as? String ?? "").contains("This week"), "row: \(row.value ?? "")")
    }

    /// Export everything, import it into an empty store, export again: the
    /// two files match (runs inside the app with demo data).
    @MainActor
    func testBackupRoundTrip() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "today", "-demoData", "-backupSelfTest"]
        app.launch()
        let result = app.staticTexts["backup.selftest"]
        app.scrollTo(result)
        XCTAssertTrue(result.waitForExistence(timeout: 15))
        XCTAssertTrue(result.label.hasPrefix("Backup check passed"), result.label)
        XCTAssertTrue(result.label.hasSuffix("hand-written file OK"), result.label)

        // Both buttons open their file dialog (only one did when both
        // dialogs were attached to the same view).
        app.buttons["backup.import"].tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "Import opened no file picker")
        cancel.tap()
        let export = app.buttons["backup.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 10))
        sleep(1)
        export.tap()
        // The save dialog covers the list (its own buttons aren't always
        // visible to tests).
        let covered = NSPredicate { _, _ in !export.exists || !export.isHittable }
        let opened = XCTWaiter().wait(for: [expectation(for: covered, evaluatedWith: nil)], timeout: 10) == .completed
        if !opened { add(XCTAttachment(string: app.debugDescription)) }
        XCTAssertTrue(opened, "Export opened no save dialog")
    }
}
