import Foundation
import Testing
import TrackerCore

@Suite struct BackupTests {
    private let goalID = UUID()
    private let milestoneID = UUID()

    private let sample: ExportFile

    init() {
        let goalID = self.goalID
        let milestoneID = self.milestoneID
        sample = ExportFile(
            exportedAt: Date(timeIntervalSince1970: 1_800_000_000),
            categories: [CategoryRecord(id: UUID(), name: "Health", colorKey: "olive", order: 0)],
            goals: [GoalRecord(id: goalID, title: "Lose 30 lbs", horizon: "longTerm", measurement: "targetValue",
                               targetValue: 185, startValue: 215, unit: "lbs")],
            milestones: [MilestoneRecord(id: milestoneID, goalID: goalID, title: "Reach 210 lbs", checkpointValue: 210)],
            tasks: [TaskRecord(id: UUID(), title: "Gym", priority: 2, milestoneID: milestoneID,
                               subtasks: [SubtaskRecord(id: UUID(), title: "Stretch", isDone: true)],
                               recurrence: RecurrenceRecord(frequency: "weekly", mode: "timesPerPeriod", timesPerPeriod: 3),
                               completions: [CompletionRecord(id: UUID(), occurrenceDate: Date(timeIntervalSince1970: 1_799_000_000))])],
            progressEntries: [ProgressEntryRecord(id: UUID(), goalID: goalID, date: Date(timeIntervalSince1970: 1_799_500_000), value: 209)],
            notes: [NoteRecord(id: UUID(), text: "Ideas\nOne", richText: Data([1, 2, 3]))]
        )
    }

    @Test func roundTrip() throws {
        let data = try ExportCodec.encode(sample)
        #expect(try ExportCodec.decode(data) == sample)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"format\" : \"utility-export\""))
        // Times keep their milliseconds.
        var precise = sample
        precise.exportedAt = Date(timeIntervalSince1970: 1_800_000_000.123)
        let back = try ExportCodec.decode(ExportCodec.encode(precise))
        #expect(abs((back.exportedAt?.timeIntervalSince1970 ?? 0) - 1_800_000_000.123) < 0.0005)
    }

    @Test func handWrittenFileWithDayDatesAndNoIDs() throws {
        let json = """
        {
          "tasks": [
            { "title": "Book dentist", "dueDate": "2026-12-31", "dueIsWeek": true },
            { "title": "Pay rent", "dueDate": "2027-01-01T09:00", "hasDueTime": true, "priority": 3 }
          ],
          "goals": [ { "title": "Read 12 books" } ]
        }
        """
        var calendar = Calendar(identifier: .gregorian)
        let zone = TimeZone(identifier: "America/New_York")!
        calendar.timeZone = zone
        let file = try ExportCodec.decode(Data(json.utf8), timeZone: zone)
        #expect(file.tasks?.count == 2)
        #expect(file.tasks?[0].dueDate == calendar.date(from: DateComponents(year: 2026, month: 12, day: 31)))
        #expect(file.tasks?[1].dueDate == calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 9)))

        let plan = ImportPlan.make(file, existing: ExistingIDs())
        #expect(plan.file.tasks?.allSatisfy { $0.id != nil } == true)
        #expect(plan.summary == "1 goal (1 new)\n2 tasks (2 new)")
        #expect(plan.warnings.isEmpty)
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: ImportError.notAnExport) { try ExportCodec.decode(Data(#"{"name": "x"}"#.utf8)) }
        #expect(throws: ImportError.notAnExport) { try ExportCodec.decode(Data(#"{"format": "other", "tasks": []}"#.utf8)) }
        #expect(throws: ImportError.newerVersion(2)) { try ExportCodec.decode(Data(#"{"format": "utility-export", "version": 2}"#.utf8)) }
        do {
            _ = try ExportCodec.decode(Data(#"{"tasks": [{"priority": 1}]}"#.utf8))
            Issue.record("should fail")
        } catch let error as ImportError {
            #expect(error.message.contains("title"), "says what's missing: \(error.message)")
        } catch {
            Issue.record("wrong error \(error)")
        }
    }

    @Test func planCountsNewAndUpdatedAndDropsBrokenLinks() {
        var file = sample
        let ghost = UUID()
        file.milestones?.append(MilestoneRecord(goalID: ghost, title: "Orphan"))
        file.tasks?.append(TaskRecord(title: "Linked to nothing", categoryID: ghost, goalID: ghost))
        file.progressEntries?.append(ProgressEntryRecord(goalID: ghost, date: Date(), value: 1))

        let existing = ExistingIDs(goals: [goalID])
        let plan = ImportPlan.make(file, existing: existing)
        #expect(plan.file.milestones?.count == 1, "orphan milestone skipped")
        #expect(plan.file.progressEntries?.count == 1)
        let unlinked = plan.file.tasks?.first { $0.title == "Linked to nothing" }
        #expect(unlinked?.categoryID == nil && unlinked?.goalID == nil)
        #expect(plan.summary.contains("1 goal (1 updated)"))
        #expect(plan.summary.contains("2 tasks (2 new)"))
        #expect(plan.warnings.count == 4)
    }

    @Test func goalsCanLinkToMilestonesInTheSameFile() {
        var file = sample
        file.goals?.append(GoalRecord(title: "Improve nutrition", horizon: "shortTerm", parentMilestoneID: milestoneID))
        let plan = ImportPlan.make(file, existing: ExistingIDs())
        #expect(plan.file.goals?.last?.parentMilestoneID == milestoneID)
        #expect(plan.warnings.isEmpty)
    }
}

@Suite struct FileNormalizerTests {
    /// A file written by hand or by an AI, with its own spellings.
    let file = """
    {
      "categories": [{ "id": "A1A1A1A1-0000-4000-8000-000000000001", "name": "Running" }],
      "goals": [
        { "id": "A1A1A1A1-0000-4000-8000-000000000002", "title": "Run a 10K", "type": "longTerm",
          "categoryId": "A1A1A1A1-0000-4000-8000-000000000001" },
        { "id": "A1A1A1A1-0000-4000-8000-000000000003", "title": "Run three times a week", "type": "short-term",
          "parentGoalId": "A1A1A1A1-0000-4000-8000-000000000002" }
      ],
      "milestones": [
        { "goalId": "A1A1A1A1-0000-4000-8000-000000000002", "title": "Run 5K", "notes": "First milestone", "order": 0 }
      ],
      "tasks": [
        { "title": "Go for a run", "goalId": "A1A1A1A1-0000-4000-8000-000000000003",
          "categoryId": "A1A1A1A1-0000-4000-8000-000000000001",
          "recurrence": { "frequency": "Weekly", "count": 3 } },
        { "title": "Buy shoes", "isCompleted": true },
        { "title": "Sign up for a race", "isCompleted": false }
      ],
      "notes": [], "progressEntries": [], "timeEntries": [], "format": "utility-export", "version": 1
    }
    """

    @Test func readsOtherSpellings() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let (decoded, notes) = try ExportCodec.read(Data(file.utf8), now: now)
        let goals = try #require(decoded.goals)
        #expect(goals[0].horizon == "longTerm")
        #expect(goals[1].horizon == "shortTerm")
        #expect(goals[1].parentGoalID == goals[0].id)
        #expect(decoded.milestones?.first?.goalID == goals[0].id)
        let tasks = try #require(decoded.tasks)
        #expect(tasks[0].goalID == goals[1].id)
        #expect(tasks[0].categoryID != nil)
        #expect(tasks[0].recurrence?.frequency == "weekly")
        #expect(tasks[0].recurrence?.mode == "timesPerPeriod")
        #expect(tasks[0].recurrence?.timesPerPeriod == 3)
        #expect(tasks[1].completedAt == now)
        #expect(tasks[2].completedAt == nil)
        // Goal categories and milestone notes are kept now.
        #expect(notes.isEmpty, "\(notes)")
        #expect(goals[0].categoryID == decoded.categories?.first?.id)
        #expect(decoded.milestones?.first?.notes == "First milestone")

        let plan = ImportPlan.make(decoded, existing: ExistingIDs(), notes: notes)
        #expect(plan.summary == "1 category (1 new)\n2 goals (2 new)\n1 milestone (1 new)\n3 tasks (3 new)")
        #expect(!plan.warnings.contains { $0.contains("skipped") })
    }

    /// Every field the app writes is one the normalizer knows (so nothing
    /// the app exports is reported as ignored).
    @Test func knowsEveryExportedField() throws {
        let id = UUID()
        let date = Date(timeIntervalSince1970: 0)
        let full = ExportFile(
            exportedAt: date,
            categories: [CategoryRecord(id: id, name: "c", colorKey: "olive", order: 0)],
            goals: [GoalRecord(id: id, title: "g", notes: "n", horizon: "longTerm", measurement: "numeric", targetValue: 1,
                               startValue: 0, unit: "u", frequencyPeriod: "week", startDate: date, dueDate: date,
                               status: "active", createdAt: date, parentGoalID: id, parentMilestoneID: id,
                               categoryID: id, milestoneGrace: 3, healthMetric: "weight", workoutFilter: "Running")],
            milestones: [MilestoneRecord(id: id, goalID: id, title: "m", notes: "n", dueDate: date, completedAt: date, autoComplete: true,
                                         weight: 1, order: 0, checkpointValue: 1)],
            tasks: [TaskRecord(id: id, title: "t", notes: "n", priority: 1, dueDate: date, hasDueTime: false, dueIsWeek: false,
                               reminderOffsetMinutes: 0, completedAt: date, createdAt: date, categoryID: id, goalID: id,
                               milestoneID: id, subtasks: [SubtaskRecord(id: id, title: "s", isDone: true)],
                               recurrence: RecurrenceRecord(frequency: "weekly", interval: 1, weekdays: [1], dayOfMonth: 1,
                                                            mode: "fixed", timesPerPeriod: 1, endDate: date, anchor: date),
                               completions: [CompletionRecord(id: id, occurrenceDate: date, completedAt: date, workoutKey: "running|1")],
                               pauses: [PauseRecord(id: id, start: date, end: date)], workoutFilter: "", workoutsSince: date)],
            progressEntries: [ProgressEntryRecord(id: id, goalID: id, date: date, value: 1, note: "n")],
            timeEntries: [TimeEntryRecord(id: id, start: date, end: date, note: "n", taskID: id, goalID: id)],
            notes: [NoteRecord(id: id, text: "x", richText: Data([1]), createdAt: date, updatedAt: date, pinnedAt: date)],
            healthSamples: [HealthSampleRecord(id: id, metric: "steps", date: date, value: 8000)],
            workouts: [WorkoutRecord(id: id, type: "Running", start: date, minutes: 45, distanceKm: 6.2, calories: 410)])
        let (decoded, notes) = try ExportCodec.read(ExportCodec.encode(full))
        #expect(notes.isEmpty, "\(notes)")
        #expect(decoded == full)
    }
}
