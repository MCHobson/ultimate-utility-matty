import Foundation

/// What happened to one occurrence of a fixed-schedule task.
public enum OccurrenceOutcome: String, Hashable, Sendable {
    /// Completed before the next occurrence came due (late still counts, rule a).
    case done
    /// Not completed before the next occurrence came due.
    case missed
    /// Due, or still open, while the task was paused (rule f).
    case paused
    /// Still open: the next occurrence hasn't come due yet.
    case pending
}

public struct OccurrenceRecord: Hashable, Sendable {
    public var date: Date
    public var outcome: OccurrenceOutcome
    /// True when a grace pass forgave this miss.
    public var forgiven: Bool
}

/// A task's habit state, always worked out from the completion log and pauses,
/// never stored (PLAN.md §3.1).
public struct HabitStatus: Hashable, Sendable {
    /// Completions in a row. A forgiven miss keeps it (rule c).
    public var streak: Int
    public var bestStreak: Int
    public var hasBadge: Bool
    public var hasGracePass: Bool
    /// Completions toward the next grace pass, 0 while one is held.
    public var towardPass: Int
    public var isPaused: Bool
    public var doneCount: Int
    public var missedCount: Int
    /// Oldest first, including the open occurrence if there is one.
    public var history: [OccurrenceRecord]
    public var thresholds: HabitThresholds

    /// "Habit in progress n/5" counts up to the badge threshold.
    public var towardBadge: Int { min(streak, thresholds.badgeStreak) }

    /// Share of settled occurrences done before the next came due
    /// (used by habit-based goals, rule g). nil before anything has settled.
    public var keptRate: Double? {
        let settled = doneCount + missedCount
        return settled == 0 ? nil : Double(doneCount) / Double(settled)
    }
}

public enum HabitEngine {
    /// Each occurrence from the anchor up to now, with what happened to it.
    /// Returns [] for after-completion tasks, which can't be missed (rule b).
    public static func outcomes(_ info: RecurrenceInfo, hasDueTime: Bool, context: DateContext) -> [OccurrenceRecord] {
        guard info.rule.isHabitEligible else { return [] }
        if info.rule.mode == .timesPerPeriod { return periodOutcomes(info, context: context) }
        let calendar = context.calendar
        var occurrences: [Date] = []
        info.rule.forEachOccurrence(anchor: info.anchor, calendar: calendar) { occurrence in
            occurrences.append(occurrence)
            // Collect one occurrence past now, so the last due one knows its window.
            return RecurrenceEngine.comesDue(occurrence, hasDueTime: hasDueTime, calendar: calendar) <= context.now
        }

        var records: [OccurrenceRecord] = []
        for (index, occurrence) in occurrences.enumerated() {
            let opens = RecurrenceEngine.comesDue(occurrence, hasDueTime: hasDueTime, calendar: calendar)
            guard opens <= context.now else { break } // not due yet
            let next = index + 1 < occurrences.count ? occurrences[index + 1] : nil
            let closes = next.map { RecurrenceEngine.comesDue($0, hasDueTime: hasDueTime, calendar: calendar) }
            let settled = closes.map { $0 <= context.now } ?? false

            let completion = info.completions
                .filter { calendar.isDate($0.occurrenceDate, inSameDayAs: occurrence) }
                .min { $0.completedAt < $1.completedAt }
            let completedInTime = completion.map { done in closes.map { done.completedAt < $0 } ?? true } ?? false

            // Paused if due during a pause, or still open when a pause began.
            let windowEnd = closes ?? context.now
            let pausedDuringWindow = info.pauses.contains { pause in
                pause.contains(opens)
                    || (pause.start >= opens && pause.start < windowEnd
                        && !(completion.map { $0.completedAt <= pause.start } ?? false))
            }

            let outcome: OccurrenceOutcome
            if completedInTime {
                outcome = .done
            } else if pausedDuringWindow {
                outcome = .paused
            } else if settled {
                outcome = .missed
            } else {
                outcome = .pending
            }
            records.append(OccurrenceRecord(date: occurrence, outcome: outcome, forgiven: false))
        }
        return records
    }

    /// "N times a week": each round is done once it has N completions (even
    /// mid-round), paused if it fell short and a pause overlapped it, and
    /// missed if it ended short otherwise.
    static func periodOutcomes(_ info: RecurrenceInfo, context: DateContext) -> [OccurrenceRecord] {
        let rule = info.rule
        let periods = rule.periods(anchor: info.anchor, through: context.now, calendar: context.calendar)
        return periods.map { period in
            let completions = info.completions.map(\.completedAt).filter { period.contains($0) }.sorted()
            let doneAt = completions.count >= rule.timesPerPeriod ? completions[rule.timesPerPeriod - 1] : nil
            let paused = info.pauses.contains { pause in
                pause.start < period.end && (pause.end ?? .distantFuture) > period.start
            }
            let outcome: OccurrenceOutcome
            if doneAt != nil {
                outcome = .done
            } else if paused {
                outcome = .paused
            } else if period.end <= context.now {
                outcome = .missed
            } else {
                outcome = .pending
            }
            return OccurrenceRecord(date: period.start, outcome: outcome, forgiven: false)
        }
    }

    public static func status(
        _ info: RecurrenceInfo,
        hasDueTime: Bool,
        thresholds: HabitThresholds = .default,
        context: DateContext
    ) -> HabitStatus? {
        guard info.rule.isHabitEligible else { return nil }
        var records = outcomes(info, hasDueTime: hasDueTime, context: context)

        var streak = 0, best = 0, towardPass = 0
        var passes = 0, badge = false, done = 0, missed = 0
        for index in records.indices {
            switch records[index].outcome {
            case .done:
                done += 1
                streak += 1
                best = max(best, streak)
                if streak >= thresholds.badgeStreak { badge = true }
                if passes < thresholds.maxGracePasses {
                    towardPass += 1
                    if towardPass >= thresholds.gracePassInterval {
                        passes += 1
                        towardPass = 0
                    }
                }
            case .missed:
                missed += 1
                if passes > 0 {
                    // Rule c: the streak is kept and the count to the next pass restarts.
                    passes -= 1
                    towardPass = 0
                    records[index].forgiven = true
                } else {
                    // Rule 3: back to a plain task. Rule d: best streak is kept.
                    streak = 0
                    towardPass = 0
                    badge = false
                }
            case .paused, .pending:
                break
            }
        }

        return HabitStatus(
            streak: streak,
            bestStreak: best,
            hasBadge: badge,
            hasGracePass: passes > 0,
            towardPass: towardPass,
            isPaused: info.isPaused(at: context.now),
            doneCount: done,
            missedCount: missed,
            history: records,
            thresholds: thresholds
        )
    }
}
