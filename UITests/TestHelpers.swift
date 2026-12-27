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

    /// Scrolls up in short, slow drags (no momentum, so nothing is skipped)
    /// until the element is on screen.
    @MainActor
    func scrollTo(_ element: XCUIElement, attempts: Int = 12) {
        for _ in 0..<attempts where !(element.exists && element.isHittable) {
            let start = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            let end = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
    }
}
