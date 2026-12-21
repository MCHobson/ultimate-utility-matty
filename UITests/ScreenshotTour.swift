import XCTest

/// Opens each Tracker screen in light and dark mode and attaches a screenshot.
/// CI exports the attachments so screens can be reviewed without a Mac.
final class ScreenshotTour: XCTestCase {
    private let screens = ["today", "tasks", "goals", "habits", "insights"]

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testCaptureEveryScreen() {
        for appearance in ["light", "dark"] {
            for screen in screens {
                let app = XCUIApplication()
                app.launchArguments = ["-screen", screen, "-appearance", appearance, "-demoData"]
                app.launch()
                XCTAssertTrue(app.navigationBars[screen.capitalized].waitForExistence(timeout: 10),
                              "\(screen) did not open")

                let attachment = XCTAttachment(screenshot: app.screenshot())
                attachment.name = "\(screen)-\(appearance)"
                attachment.lifetime = .keepAlways
                add(attachment)
                app.terminate()
            }
        }
    }
}
