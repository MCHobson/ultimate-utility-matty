import XCTest

/// Opens each Tracker screen with demo data in light and dark mode and
/// attaches screenshots. CI publishes them to the ci-screenshots branch.
final class ScreenshotTour: XCTestCase {
    private let screens = ["today", "tasks", "goals", "habits", "insights"]

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testCaptureEveryScreen() {
        for appearance in ["light", "dark"] {
            for screen in screens {
                let app = launch(screen: screen, appearance: appearance)
                XCTAssertTrue(app.navigationBars[screen.capitalized].waitForExistence(timeout: 10),
                              "\(screen) did not open")
                capture(app, "\(screen)-\(appearance)")

                if screen == "tasks" {
                    captureTaskSheets(app, appearance: appearance)
                }
                if screen == "goals" {
                    captureGoalScreens(app, appearance: appearance)
                }
                if screen == "habits" {
                    captureHabitScreens(app, appearance: appearance)
                }
                if screen == "insights" {
                    app.swipeUp()
                    capture(app, "insights2-\(appearance)")
                    app.swipeUp()
                    capture(app, "insights3-\(appearance)")
                }
                app.terminate()
            }
        }
    }

    @MainActor
    private func captureTaskSheets(_ app: XCUIApplication, appearance: String) {
        app.buttons["Add task"].tap()
        XCTAssertTrue(app.navigationBars["New task"].waitForExistence(timeout: 5))
        capture(app, "newtask-\(appearance)")
        app.buttons["Cancel"].tap()

        app.buttons["Submit practice test A"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        capture(app, "edittask-\(appearance)")
        app.buttons["Cancel"].tap()

        // Time section of a task with a running timer and a past session.
        app.buttons["Watch module 4"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        let logTime = app.buttons["Log time"]
        for _ in 0..<4 where !logTime.isHittable { app.swipeUp() }
        capture(app, "tasktime-\(appearance)")
        logTime.tap()
        XCTAssertTrue(app.navigationBars["Log time"].waitForExistence(timeout: 5))
        capture(app, "logtime-\(appearance)")
        app.navigationBars["Log time"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        app.navigationBars["Edit task"].buttons["Cancel"].tap()
    }

    @MainActor
    private func captureGoalScreens(_ app: XCUIApplication, appearance: String) {
        app.buttons["Get AWS certified"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Get AWS certified"].waitForExistence(timeout: 5))
        capture(app, "goaldetail-\(appearance)")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Finish the course'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Finish the course"].waitForExistence(timeout: 5))
        capture(app, "milestone-\(appearance)")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["Save $100"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Save $100"].waitForExistence(timeout: 5))
        capture(app, "numericgoal-\(appearance)")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["Study for 100 hours"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Study for 100 hours"].waitForExistence(timeout: 5))
        capture(app, "durationgoal-\(appearance)")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let weight = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lose 30 lbs'")).firstMatch
        for _ in 0..<4 where !(weight.exists && weight.isHittable) { app.swipeUp() }
        weight.tap()
        XCTAssertTrue(app.navigationBars["Lose 30 lbs"].waitForExistence(timeout: 5))
        capture(app, "weightgoal-\(appearance)")
        app.swipeUp()
        capture(app, "weightgoal2-\(appearance)")
    }

    @MainActor
    private func captureHabitScreens(_ app: XCUIApplication, appearance: String) {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read 20 pages'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        let repeatPicker = app.buttons["repeat.frequency"]
        for _ in 0..<4 where !repeatPicker.isHittable { app.swipeUp() }
        capture(app, "taskrepeat-\(appearance)")
        let status = app.descendants(matching: .any)["habit.status"]
        for _ in 0..<4 where !(status.exists && status.isHittable) { app.swipeUp() }
        capture(app, "taskhabit-\(appearance)")
        app.navigationBars["Edit task"].buttons["Cancel"].tap()

        let run = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Run'")).firstMatch
        for _ in 0..<4 where !(run.exists && run.isHittable) { app.swipeUp() }
        run.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        let times = app.descendants(matching: .any)["repeat.times"]
        for _ in 0..<4 where !(times.exists && times.isHittable) { app.swipeUp() }
        capture(app, "taskweekly-\(appearance)")
        app.navigationBars["Edit task"].buttons["Cancel"].tap()
    }

    @MainActor
    private func launch(screen: String, appearance: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", screen, "-appearance", appearance, "-demoData"]
        app.launch()
        return app
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
