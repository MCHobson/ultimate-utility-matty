import XCTest

/// Opens each Tracker screen with demo data in light and dark mode and
/// attaches screenshots. CI publishes them to the ci-screenshots branch.
final class ScreenshotTour: XCTestCase {
    private let screens = ["today", "tracker", "habits", "insights", "notes"]

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testCaptureEveryScreen() {
        for appearance in ["light", "dark"] {
            for screen in screens {
                var app = launch(screen: screen, appearance: appearance)
                XCTAssertTrue(app.navigationBars[screen.capitalized].waitForExistence(timeout: 10),
                              "\(screen) did not open")
                capture(app, "\(screen)-\(appearance)")

                if screen == "tracker" {
                    let boxes = app.buttons["tracker.habits"]
                    app.scrollTo(boxes, attempts: 10)
                    capture(app, "tracker2-\(appearance)")
                    app.terminate()
                    app = launch(screen: screen, appearance: appearance)
                    captureTaskSheets(app, appearance: appearance)
                    app.terminate()
                    app = launch(screen: screen, appearance: appearance)
                    captureGoalScreens(app, appearance: appearance)
                    app.terminate()
                    app = launch(screen: "health", appearance: appearance)
                    XCTAssertTrue(app.navigationBars["Health"].waitForExistence(timeout: 10))
                    capture(app, "health-\(appearance)")
                    app.buttons["health.weight"].tap()
                    XCTAssertTrue(app.navigationBars["Weight"].waitForExistence(timeout: 5))
                    capture(app, "healthweight-\(appearance)")
                    app.navigationBars["Weight"].buttons["Done"].tap()
                    app.buttons["health.workouts"].tap()
                    XCTAssertTrue(app.navigationBars["Workouts"].waitForExistence(timeout: 5))
                    capture(app, "workouts-\(appearance)")
                }
                if screen == "habits" {
                    captureHabitScreens(app, appearance: appearance)
                }
                if screen == "notes" {
                    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'App ideas'")).firstMatch.tap()
                    XCTAssertTrue(app.textViews["note.editor"].waitForExistence(timeout: 5))
                    capture(app, "note-\(appearance)")
                    app.navigationBars.buttons.element(boundBy: 0).tap()
                    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Weekend errands'")).firstMatch.tap()
                    XCTAssertTrue(app.textViews["note.editor"].waitForExistence(timeout: 5))
                    app.textViews["note.editor"].tap()
                    capture(app, "notekeyboard-\(appearance)")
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
        app.buttons["tracker.add"].tap()
        XCTAssertTrue(app.buttons["Long-term goal"].waitForExistence(timeout: 5))
        capture(app, "addmenu-\(appearance)")
        app.buttons["Task"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["New task"].waitForExistence(timeout: 5))
        capture(app, "newtask-\(appearance)")
        app.buttons["Cancel"].tap()

        let practice = app.buttons["Submit practice test A"].firstMatch
        app.scrollTo(practice)
        practice.tap()
        XCTAssertTrue(app.navigationBars["Edit task"].waitForExistence(timeout: 5))
        capture(app, "edittask-\(appearance)")
        app.buttons["Cancel"].tap()

        // Time section of a task with a running timer and a past session.
        let watch = app.buttons["Watch module 4"].firstMatch
        app.scrollTo(watch)
        watch.tap()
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
        app.navigationBars["Lose 30 lbs"].buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit goal"].waitForExistence(timeout: 5))
        app.swipeUp()
        capture(app, "goaleditor-\(appearance)")
        app.navigationBars["Edit goal"].buttons["Cancel"].tap()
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
