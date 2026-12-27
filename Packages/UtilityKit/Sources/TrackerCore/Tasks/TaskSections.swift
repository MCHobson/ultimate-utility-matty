import Foundation

/// The groups the Tasks tab shows, in display order.
public enum TaskSection: String, CaseIterable, Sendable {
    case overdue, today, thisWeek, upcoming, someday, completed

    public var title: String {
        switch self {
        case .overdue: "Overdue"
        case .today: "Today"
        case .thisWeek: "This week"
        case .upcoming: "Upcoming"
        case .someday: "No date"
        case .completed: "Completed"
        }
    }
}

public struct TaskGroup: Equatable, Sendable {
    public let section: TaskSection
    public let tasks: [TaskSnapshot]
}

public enum TaskSections {
    /// Groups tasks for the Tasks tab. Empty groups are left out.
    ///
    /// - Overdue and Today: priority-queue order.
    /// - Upcoming: soonest first, then priority.
    /// - No date: highest priority first, then oldest.
    /// - Completed: most recently completed first.
    public static func group(
        _ tasks: [TaskSnapshot],
        goalPace: [UUID: GoalPace] = [:],
        in context: DateContext
    ) -> [TaskGroup] {
        var buckets: [TaskSection: [TaskSnapshot]] = [:]
        for task in tasks {
            buckets[section(for: task, in: context), default: []].append(task)
        }
        let queueOrder: (TaskSnapshot, TaskSnapshot) -> Bool = {
            PriorityQueue.isOrderedBefore($0, $1, goalPace: goalPace, context: context)
        }
        return TaskSection.allCases.compactMap { section in
            guard let items = buckets[section], !items.isEmpty else { return nil }
            let sorted: [TaskSnapshot]
            switch section {
            case .overdue, .today, .thisWeek:
                sorted = items.sorted(by: queueOrder)
            case .upcoming:
                sorted = items.sorted {
                    if $0.dueDate != $1.dueDate { return ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
                    return queueOrder($0, $1)
                }
            case .someday:
                sorted = items.sorted(by: queueOrder)
            case .completed:
                sorted = items.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
            }
            return TaskGroup(section: section, tasks: sorted)
        }
    }

    public static func section(for task: TaskSnapshot, in context: DateContext) -> TaskSection {
        switch task.dueStatus(in: context) {
        case .completed: .completed
        case .overdue: .overdue
        case .dueToday: .today
        case .dueThisWeek: .thisWeek
        case .upcoming: .upcoming
        case .noDueDate: .someday
        }
    }
}

/// "Sometime this week" due dates.
public enum WeekDue {
    /// The start of the last day of the week that contains `date`, using the
    /// calendar's first weekday (the "Week starts on" setting).
    public static func lastDay(ofWeekContaining date: Date, calendar: Calendar) -> Date {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date),
              let last = calendar.date(byAdding: .day, value: -1, to: week.end) else {
            return calendar.startOfDay(for: date)
        }
        return calendar.startOfDay(for: last)
    }

    /// The first day of a week task's week (six days before its last day).
    public static func firstDay(forLastDay lastDay: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: lastDay)) ?? lastDay
    }
}
