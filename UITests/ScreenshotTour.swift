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
