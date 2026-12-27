import XCTest

/// Notes: write a note with a checklist, find it with search, pin it, delete it.
final class NotesFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testWriteSearchPinAndDelete() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "notes", "-inMemory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["No notes yet"].waitForExistence(timeout: 10))
        app.buttons["New note"].tap()
        let editor = app.textViews["note.editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.tap()
        editor.typeText("Gift ideas\n")
        app.buttons["note.format.Checklist"].tap()
        editor.typeText("Book for Sam\n")
        editor.typeText("Candles")
        let text = editor.value as? String ?? ""
        XCTAssertTrue(text.contains("☐ Book for Sam\n☐ Candles"), "checklist continues on Return: \(text)")

        // Bold a word with the toolbar (no crash, text unchanged).
        editor.doubleTap()
        app.buttons["note.format.Bold"].tap()

        app.navigationBars.buttons.element(boundBy: 0).tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Gift ideas")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("0 of 2 done"), "row: \(row.label)")

        // Search
        let search = app.searchFields["Search notes"]
        search.tap()
        search.typeText("candles")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        search.typeText(" zebra")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "every word must match")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        // Pin, then delete
        row.swipeRight()
        app.buttons["Pin"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Pinned")).firstMatch
            .waitForExistence(timeout: 5))
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No notes yet"].waitForExistence(timeout: 10))
    }

    /// An empty new note is thrown away when you go back.
    @MainActor
    func testEmptyNoteIsDiscarded() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "notes", "-inMemory"]
        app.launch()
        XCTAssertTrue(app.staticTexts["No notes yet"].waitForExistence(timeout: 10))
        app.buttons["New note"].tap()
        XCTAssertTrue(app.textViews["note.editor"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["No notes yet"].waitForExistence(timeout: 10))
    }
}
