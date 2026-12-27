import XCTest

extension XCUIApplication {
    /// The Tracker tab's single add button, then one of its choices
    /// ("Task", "Long-term goal", "Short-term goal").
    @MainActor
    func addNew(_ item: String) {
        buttons["tracker.add"].tap()
        let option = buttons[item].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), "\(item) in the add menu")
        option.tap()
    }

    /// Swipes up until the element is on screen.
    @MainActor
    func scrollTo(_ element: XCUIElement, attempts: Int = 6) {
        for _ in 0..<attempts where !(element.exists && element.isHittable) { swipeUp() }
    }
}
