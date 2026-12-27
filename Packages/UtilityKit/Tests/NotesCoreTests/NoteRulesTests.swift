import Foundation
import NotesCore
import Testing

@Suite struct NoteRulesTests {
    @Test func titleAndPreviewSkipBlankLinesAndMarkers() {
        let text = "\n  Gift ideas \n\n☐ Book for Sam\n☑ Candles"
        #expect(NoteRules.title(of: text) == "Gift ideas")
        #expect(NoteRules.preview(of: text) == "Book for Sam")
        #expect(NoteRules.title(of: "• Only a bullet") == "Only a bullet")
        #expect(NoteRules.title(of: " \n• \n") == "New note")
        #expect(NoteRules.isEmpty("☐ \n\n"))
        #expect(!NoteRules.isEmpty("x"))
    }

    @Test func checklistSummaryCountsItems() {
        #expect(NoteRules.checklistSummary(of: "List\n☐ a\n☑ b\n☑ c\n• d") == "2 of 3 done")
        #expect(NoteRules.checklistSummary(of: "Just text\n• bullet") == nil)
    }

    @Test func pinnedFirstThenMostRecentlyEdited() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let old = NoteSummary(plainText: "old", updatedAt: base)
        let new = NoteSummary(plainText: "new", updatedAt: base.addingTimeInterval(60))
        let pinnedEarly = NoteSummary(plainText: "p1", updatedAt: base, pinnedAt: base)
        let pinnedLate = NoteSummary(plainText: "p2", updatedAt: base, pinnedAt: base.addingTimeInterval(10))
        let result = NoteRules.sorted([old, pinnedEarly, new, pinnedLate])
        #expect(result.pinned.map(\.plainText) == ["p2", "p1"])
        #expect(result.others.map(\.plainText) == ["new", "old"])
    }

    @Test func searchMatchesEveryWordIgnoringCaseAndAccents() {
        let note = NoteSummary(plainText: "Café ideas\nOpen a small coffee bar", updatedAt: Date())
        #expect(NoteRules.matches(note, query: ""))
        #expect(NoteRules.matches(note, query: "cafe"))
        #expect(NoteRules.matches(note, query: "COFFEE ideas"))
        #expect(!NoteRules.matches(note, query: "coffee tea"))
    }

    @Test func returnContinuesOrEndsLists() {
        #expect(NoteRules.returnAction(onLine: "Plain") == .newline)
        #expect(NoteRules.returnAction(onLine: "• Milk") == .continueList(.bullet))
        #expect(NoteRules.returnAction(onLine: "☑ Done item") == .continueList(.unchecked))
        #expect(NoteRules.returnAction(onLine: "☐ ") == .endList(.unchecked))
        #expect(NoteRules.returnAction(onLine: "•  ") == .endList(.bullet))
    }

    @Test func togglingMarkersSwitchesKindOrRemoves() {
        #expect(NoteRules.toggling(.bullet, on: "Milk") == "• Milk")
        #expect(NoteRules.toggling(.bullet, on: "• Milk") == "Milk")
        #expect(NoteRules.toggling(.unchecked, on: "• Milk") == "☐ Milk")
        #expect(NoteRules.toggling(.unchecked, on: "☑ Milk") == "Milk", "a checked item is still a checklist line")
        #expect(NoteMarker.unchecked.toggled == .checked && NoteMarker.checked.toggled == .unchecked)
    }

    @Test func shortDates() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.locale = Locale(identifier: "en_US")
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 15))!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let thisWeek = calendar.date(byAdding: .day, value: -3, to: now)!
        let older = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 9))!
        #expect(NoteDateText.short(yesterday, now: now, calendar: calendar) == "Yesterday")
        #expect(NoteDateText.short(thisWeek, now: now, calendar: calendar) == "Thursday")
        #expect(NoteDateText.short(older, now: now, calendar: calendar) == "Dec 3")
        #expect(NoteDateText.short(now, now: now, calendar: calendar).contains("3:00"))
    }
}
