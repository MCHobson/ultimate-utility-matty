import Foundation
import NotesCore
import SwiftData
import TrackerCore

/// Sample data for screenshots and UI tests. Only ever seeded into a
/// throwaway in-memory store (launch argument `-demoData`).
enum DemoData {
    @MainActor
    static func seed(into context: ModelContext, now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, hour: Int? = nil) -> Date {
            let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            guard let hour else { return date }
            return calendar.date(byAdding: .hour, value: hour, to: date) ?? date
        }

        let study = TaskCategory(name: "Study", colorKey: "indigo", order: 0)
        let money = TaskCategory(name: "Money", colorKey: "teal", order: 1)
        let health = TaskCategory(name: "Health", colorKey: "olive", order: 2)
        let admin = TaskCategory(name: "Admin", colorKey: "slate", order: 3)
        [study, money, health, admin].forEach(context.insert)

        func task(
            _ title: String,
            _ priority: Priority = .none,
            due: Date? = nil,
            timed: Bool = false,
            category: TaskCategory? = nil,
            done: Date? = nil,
            subtasks: [(String, Bool)] = [],
            goal: Goal? = nil,
            milestone: Milestone? = nil
        ) -> TaskItem {
            let item = TaskItem(title: title, createdAt: day(-10))
            item.priority = priority
            item.dueDate = due
            item.hasDueTime = timed
            item.category = category
            item.completedAt = done
            context.insert(item)
            item.subtasks = subtasks.enumerated().map { index, entry in
                Subtask(title: entry.0, isDone: entry.1, order: index)
            }
            item.goal = goal
            item.milestone = milestone
            return item
        }

        func goal(
            _ title: String,
            _ horizon: GoalHorizon,
            _ measurement: GoalMeasurement,
            target: Double? = nil,
            start: Double? = nil,
            unit: String = "",
            startDay: Int = -60,
            dueDay: Int? = nil,
            parentMilestone: Milestone? = nil
        ) -> Goal {
            let goal = Goal(title: title)
            goal.horizon = horizon
            goal.measurement = measurement
            goal.targetValue = target
            goal.startValue = start
            goal.unit = unit
            goal.startDate = day(startDay)
            goal.dueDate = dueDay.map { day($0) }
            goal.createdAt = day(startDay)
            context.insert(goal)
            goal.parentMilestone = parentMilestone
            return goal
        }

        func milestone(_ title: String, of goal: Goal, order: Int, dueDay: Int? = nil) -> Milestone {
            let milestone = Milestone(title: title, order: order)
            milestone.dueDate = dueDay.map { day($0) }
            context.insert(milestone)
            milestone.goal = goal
            return milestone
        }

        // Long-term → milestones → short-term → tasks (the plan's AWS example).
        let aws = goal("Get AWS certified", .longTerm, .milestoneBased, dueDay: 100)
        let course = milestone("Finish the course", of: aws, order: 0, dueDay: 20)
        let practice = milestone("Pass practice exams", of: aws, order: 1, dueDay: 50)
        let exam = milestone("Pass the real exam", of: aws, order: 2, dueDay: 100)
        let modules = goal("Finish 4 modules", .shortTerm, .taskBased, startDay: -40, dueDay: 14, parentMilestone: course)
        _ = task("Module 1", due: day(-30), category: study, done: day(-31), goal: modules)
        _ = task("Module 2", due: day(-20), category: study, done: day(-19), goal: modules)
        _ = task("Module 3", due: day(-8), category: study, done: day(-9), goal: modules)

        let savings = goal("Save $100", .shortTerm, .numeric, target: 100, unit: "$", startDay: -50, dueDay: 30)
        for (offset, amount) in [(-42, 10.0), (-28, 10), (-14, 20), (-1, 30)] {
            let entry = ProgressEntry(value: amount, date: day(offset))
            context.insert(entry)
            entry.goal = savings
        }

        // The user's example: lose 30 lbs with a milestone every 5 lbs that
        // completes itself from weigh-ins, plus the habits that drive it.
        let weight = goal("Lose 30 lbs", .longTerm, .targetValue, target: 185, start: 215, unit: "lbs", startDay: -90, dueDay: 270)
        // Down to 204, then back up a little: within the 3 lb grace, so
        // "Reach 205" stays checked and shows "now 1.5 lbs over".
        weight.milestoneGrace = 3
        weight.category = health
        for (offset, value) in [(-80, 212.0), (-60, 209), (-40, 206), (-25, 204), (-10, 203), (-3, 206.5)] {
            let entry = ProgressEntry(value: value, date: day(offset))
            context.insert(entry)
            entry.goal = weight
        }
        for (index, value) in [210.0, 205, 200, 195, 190, 185].enumerated() {
            let checkpoint = milestone("Reach \(Int(value)) lbs", of: weight, order: index)
            checkpoint.checkpointValue = value
            checkpoint.notes = "\(Int(215 - value)) lbs down in total."
        }
        let nutrition = goal("Improve nutritional habits", .shortTerm, .taskBased, startDay: -30, dueDay: 60)
        nutrition.parentGoal = weight
        nutrition.notes = "Balanced meals, less snacking."
        _ = task("Plan meals for the week", .medium, due: day(2), category: health, goal: nutrition)
        _ = task("Clear out the snack cupboard", category: health, done: day(-20), goal: nutrition)

        let exercise = goal("Exercise 3 times a week", .shortTerm, .frequency, target: 3, startDay: -30)
        exercise.parentGoal = weight
        // Adds up running distance from the demo workouts below.
        let distance = goal("Run 100 km", .shortTerm, .numeric, target: 100, unit: "km", startDay: -30, dueDay: 60)
        distance.healthMetricRaw = WorkoutSource.workoutDistance.rawValue
        distance.workoutFilter = "Running"
        distance.category = health
        let study100 = goal("Study for 100 hours", .longTerm, .duration, target: 100, startDay: -60, dueDay: 120)
        for offset in stride(from: -50, through: -1, by: 3) {
            let entry = TimeEntry(start: day(offset, hour: 19), end: day(offset, hour: 21))
            context.insert(entry)
            entry.goal = study100
        }

        let practiceA = task("Submit practice test A", .high, due: day(-1), category: study,
                 subtasks: [("Review weak areas", true), ("Take the test", false), ("Log the score", false)],
                 milestone: practice)
        let reviewTime = TimeEntry(start: day(-2, hour: 18), end: day(-2, hour: 19).addingTimeInterval(20 * 60))
        context.insert(reviewTime)
        reviewTime.task = practiceA
        _ = task("Practice test B", .medium, due: day(10), category: study, milestone: practice)
        _ = task("Book the exam", due: day(30), category: study, milestone: exam)
        let module4 = task("Watch module 4", .medium, due: day(0, hour: 17), timed: true, category: study, goal: modules)
        module4.reminderOffsetMinutes = 30
        // A timer started 25 minutes ago, plus earlier sessions on the same task.
        let running = TimeEntry(start: now.addingTimeInterval(-25 * 60), end: nil)
        context.insert(running)
        running.task = module4
        let earlier = TimeEntry(start: day(-1, hour: 20), end: day(-1, hour: 20).addingTimeInterval(50 * 60))
        context.insert(earlier)
        earlier.task = module4
        _ = task("Renew car registration", .low, due: day(4), category: admin)
        _ = task("Book dentist appointment", due: day(9), category: health)
        _ = task("Plan next quarter's budget", .medium, category: money)
        _ = task("Organize desk")
        _ = task("Pay phone bill", .high, due: day(0), category: money, done: now.addingTimeInterval(-3_600))
        _ = task("Morning run", category: health, done: now.addingTimeInterval(-20_000), goal: exercise)
        _ = task("Gym: legs", category: health, done: day(-1, hour: 7), goal: exercise)

        // Repeating tasks, one for each habit state (PLAN.md §3.1).
        /// `done(n)`: was the nth past occurrence (0 = first) completed?
        func repeating(
            _ title: String,
            _ rule: RecurrenceRule,
            anchorDay: Int,
            priority: Priority = .none,
            category: TaskCategory? = nil,
            goal: Goal? = nil,
            pausedFromDay: Int? = nil,
            done: (Int) -> Bool
        ) {
            let item = task(title, priority, due: day(anchorDay), category: category, goal: goal)
            item.recurrenceRule = rule
            item.recurrenceAnchor = day(anchorDay)
            let past = rule.occurrences(anchor: day(anchorDay), through: day(-1), calendar: calendar)
            for (index, occurrence) in past.enumerated() where done(index) {
                let completion = TaskCompletion(occurrenceDate: occurrence, completedAt: occurrence.addingTimeInterval(20 * 3600))
                context.insert(completion)
                completion.task = item
            }
            if let pausedFromDay {
                let pause = PausePeriod(start: day(pausedFromDay))
                context.insert(pause)
                pause.task = item
            }
            if let info = item.recurrenceInfo {
                item.dueDate = RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: DateContext(calendar: calendar, now: now))
            }
        }

        let reading = goal("Read every day", .shortTerm, .habitBased, target: 80, startDay: -13)
        // Habit with a grace pass: missed once early on, then 8 in a row.
        repeating("Read 20 pages", RecurrenceRule(frequency: .daily), anchorDay: -13, priority: .low,
                  category: health, goal: reading) { $0 != 4 }
        // Habit: every paycheck so far (5 in a row), today's still to do.
        repeating("Set aside $10 from paycheck", RecurrenceRule(frequency: .weekly, interval: 2), anchorDay: -70,
                  priority: .medium, category: money, goal: savings) { _ in true }
        // Almost there: Mon/Wed/Fri, the last 3 done.
        let gymRule = RecurrenceRule(frequency: .weekly, weekdays: [2, 4, 6])
        let gymPast = gymRule.occurrences(anchor: day(-12), through: day(-1), calendar: calendar).count
        repeating("Gym", gymRule, anchorDay: -12, category: health, goal: exercise) { $0 >= gymPast - 3 }
        // Paused while away, badge frozen.
        repeating("Spanish practice", RecurrenceRule(frequency: .daily), anchorDay: -12, category: study,
                  pausedFromDay: -4) { $0 < 8 }
        // Almost there, any days: 3 runs in each of the last 3 weeks, 1 so far this week.
        let weekCalendar = DateContext.trackerCalendar
        let runRule = RecurrenceRule(frequency: .weekly, mode: .timesPerPeriod, timesPerPeriod: 3)
        if let thisWeek = runRule.period(containing: now, calendar: weekCalendar),
           let firstWeek = weekCalendar.date(byAdding: .day, value: -21, to: thisWeek.start) {
            let run = task("Run", due: thisWeek.start, category: health, goal: exercise)
            run.recurrenceRule = runRule
            run.recurrenceAnchor = firstWeek
            let weeks = runRule.periods(anchor: firstWeek, through: now, calendar: weekCalendar)
            for (index, week) in weeks.enumerated() {
                let dayOffsets = index < 3 ? [[0, 2, 4], [4, 5, 6], [1, 4, 5]][index] : [0]
                for offset in dayOffsets {
                    guard let when = weekCalendar.date(byAdding: .hour, value: offset * 24 + 7, to: week.start), when < now else { continue }
                    let completion = TaskCompletion(occurrenceDate: when, completedAt: when)
                    context.insert(completion)
                    completion.task = run
                }
            }
            if let info = run.recurrenceInfo {
                run.dueDate = RecurrenceEngine.currentOccurrence(info, hasDueTime: false, context: DateContext(calendar: weekCalendar, now: now))
            }
        }
        // Repeats after completion: never missed, so no badge.
        repeating("Water plants", RecurrenceRule(frequency: .daily, interval: 3, mode: .afterCompletion), anchorDay: 1,
                  category: admin) { _ in false }

        // Due sometime this week, and one for next week.
        let thisWeekEnd = WeekDue.lastDay(ofWeekContaining: now, calendar: weekCalendar)
        task("Book dentist appointment", due: thisWeekEnd, category: health).dueIsWeek = true
        if let nextWeek = weekCalendar.date(byAdding: .day, value: 7, to: thisWeekEnd) {
            task("Clean out the garage", due: nextWeek, category: admin).dueIsWeek = true
        }

        seedNotes(into: context, now: now)
        seedHealth(into: context, today: today, calendar: calendar)
        seedWorkouts(into: context, today: today, calendar: calendar)
    }

    /// Notes with headings, bold text, bullets and a checklist.
    /// A couple of weeks of Health data, as if sent from Shortcuts. Metrics
    /// that already have data (the user's own) are left alone.
    @MainActor
    static func seedHealth(into context: ModelContext, today: Date, calendar: Calendar) {
        let existing = Set(((try? context.fetch(FetchDescriptor<HealthSample>())) ?? []).map(\.metricRaw))
        let series: [(HealthMetric, [Double])] = [
            (.weight, [207.4, 207.0, 206.8, 207.2, 206.5, 206.1, 206.6, 205.9, 206.3, 205.8, 205.4, 205.9, 205.2, 204.8]),
            (.steps, [8000, 11500, 6200, 13400, 9100, 4700, 10800, 7500]),
            (.activeEnergy, [520, 430, 610, 380, 700, 455, 590]),
            (.protein, [95.0, 110.5, 80.0, 125.0, 102.5, 88.0, 130.0]),
            (.bloodOxygen, [97.0, 96.5, 98.0, 97.5, 98.0, 97.0, 96.5]),
        ]
        for (metric, values) in series where !existing.contains(metric.rawValue) {
            for (index, value) in values.enumerated() {
                let offset = index - (values.count - 1)
                let day = calendar.date(byAdding: .day, value: offset, to: today) ?? today
                context.insert(HealthSample(metric: metric.rawValue, day: day, date: day, value: value))
            }
        }
    }

    /// Made-up workouts over the last three weeks, unless there are workouts already.
    @MainActor
    static func seedWorkouts(into context: ModelContext, today: Date, calendar: Calendar) {
        guard ((try? context.fetchCount(FetchDescriptor<Workout>())) ?? 0) == 0 else { return }
        let plan: [(Int, Int, String, Double, Double?, Double)] = [
            (-20, 7, "Running", 42, 6.1, 430), (-18, 18, "Cycling", 65, 21.5, 520), (-16, 7, "Running", 50, 7.3, 510),
            (-13, 8, "Running", 38, 5.4, 390), (-11, 17, "Strength Training", 45, nil, 280), (-9, 7, "Running", 61, 9.0, 640),
            (-6, 7, "Running", 35, 5.0, 360), (-4, 18, "Cycling", 55, 18.2, 450), (-2, 7, "Running", 47, 6.8, 480),
            (-1, 6, "Running", 30, 4.2, 300),
        ]
        for (offset, hour, type, minutes, km, calories) in plan {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let start = calendar.date(bySettingHour: hour, minute: 10, second: 0, of: day), start < Date() else { continue }
            let workout = Workout(type: type, start: start)
            workout.minutes = minutes
            workout.distanceKm = km
            workout.calories = calories
            context.insert(workout)
        }
    }

    static func seedNotes(into context: ModelContext, now: Date) {
        func note(_ lines: [NoteRichText.Line], hoursAgo: Double, pinned: Bool = false) {
            let text = NoteRichText.make(lines)
            let when = now.addingTimeInterval(-hoursAgo * 3600)
            let note = Note(plainText: text.string, richText: NoteRichText.encode(text), now: when)
            note.pinnedAt = pinned ? when : nil
            context.insert(note)
        }
        note([.heading("App ideas"),
              .body("Little things that would make Utility better:"),
              .marker(.bullet, "Salary tracker, year over year"),
              .marker(.bullet, "Widget for today's tasks"),
              .bold("Next: try the Shortcuts weight automation.")], hoursAgo: 2, pinned: true)
        note([.heading("Weekend errands"),
              .marker(.checked, "Return library books"),
              .marker(.unchecked, "Pick up dry cleaning"),
              .marker(.unchecked, "Buy gift for Sam")], hoursAgo: 5)
        note([.body("Book recommendations"),
              .body("The Pragmatic Programmer, Atomic Habits")], hoursAgo: 30)
        note([.heading("Garden plan"),
              .body("Tomatoes along the fence, herbs by the door.")], hoursAgo: 24 * 9)
    }
}
