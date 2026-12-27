import Foundation

/// Where a task stands against its due date, from the point of view of "now".
public enum DueStatus: Equatable, Sendable {
    case noDueDate
    case completed
    /// Past due. `days` is whole calendar days late (0 = earlier today, for
    /// a task with a due time).
    case overdue(days: Int)
    case dueToday
    /// A week task whose week is now (including its last day).
    case dueThisWeek(daysLeft: Int)
    /// Due on a later day (for a week task, its week starts later). `days` is calendar days from today (1 = tomorrow).
    case upcoming(days: Int)

    public var isOverdue: Bool {
        if case .overdue = self { return true }
        return false
    }
}

extension TaskSnapshot {
    /// - A task without a due time is due *during* its day: it only becomes
    ///   overdue once that day is over.
    /// - A task with a due time is overdue as soon as that time passes.
    public func dueStatus(in context: DateContext) -> DueStatus {
        if isCompleted { return .completed }
        guard let dueDate else { return .noDueDate }

        let calendar = context.calendar
        let dueDay = calendar.startOfDay(for: dueDate)
        let today = context.startOfToday
        let dayOffset = calendar.dateComponents([.day], from: today, to: dueDay).day ?? 0

        if dueIsWeek {
            if dayOffset < 0 { return .overdue(days: -dayOffset) }
            // The week is the seven days ending on its last day.
            if dayOffset <= 6 { return .dueThisWeek(daysLeft: dayOffset) }
            return .upcoming(days: dayOffset - 6)
        }

        if dayOffset < 0 { return .overdue(days: -dayOffset) }
        if dayOffset > 0 { return .upcoming(days: dayOffset) }
        if hasDueTime && dueDate < context.now { return .overdue(days: 0) }
        return .dueToday
    }

    /// True when the task belongs on the Today screen: overdue, due today,
    /// or completed today.
    public func isRelevantToday(in context: DateContext) -> Bool {
        if let completedAt { return context.isToday(completedAt) }
        switch dueStatus(in: context) {
        case .overdue, .dueToday: return true
        default: return false
        }
    }
}
