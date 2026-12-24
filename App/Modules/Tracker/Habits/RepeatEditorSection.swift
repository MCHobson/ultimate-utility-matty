import SwiftUI
import TrackerCore

/// The task editor's "Repeat" section.
struct RepeatEditorSection: View {
    @Binding var draft: TaskDraft

    var body: some View {
        Section {
            Picker("Repeat", selection: $draft.repeatFrequency.animation()) {
                Text("Never").tag(RecurrenceRule.Frequency?.none)
                Text("Daily").tag(Optional(RecurrenceRule.Frequency.daily))
                Text("Weekly").tag(Optional(RecurrenceRule.Frequency.weekly))
                Text("Monthly").tag(Optional(RecurrenceRule.Frequency.monthly))
            }
            .accessibilityIdentifier("repeat.frequency")
            .onChange(of: draft.repeatFrequency) { _, frequency in
                // A repeating task needs a first due date.
                if frequency != nil && !draft.hasDueDate { draft.hasDueDate = true }
                // "Times a day" isn't offered.
                if frequency == .daily && draft.repeatMode == .timesPerPeriod { draft.repeatMode = .fixed }
            }

            if let frequency = draft.repeatFrequency {
                Picker("How", selection: $draft.repeatMode.animation()) {
                    Text(frequency == .weekly ? "On set days" : "On a schedule").tag(RecurrenceRule.Mode.fixed)
                    if frequency != .daily {
                        Text(frequency == .weekly ? "Times a week, any days" : "Times a month, any days")
                            .tag(RecurrenceRule.Mode.timesPerPeriod)
                    }
                    Text("After I complete it").tag(RecurrenceRule.Mode.afterCompletion)
                }
                .accessibilityIdentifier("repeat.mode")
            }

            if let frequency = draft.repeatFrequency, draft.repeatMode == .timesPerPeriod {
                Stepper(value: $draft.repeatTimes, in: 1...(frequency == .weekly ? 7 : 31)) {
                    LabeledContent(frequency == .weekly ? "Times a week" : "Times a month", value: "\(draft.repeatTimes)")
                }
                .accessibilityIdentifier("repeat.times")
            } else if let frequency = draft.repeatFrequency {
                Stepper(value: $draft.repeatInterval, in: 1...30) {
                    LabeledContent("Every", value: everyText(frequency))
                }
                if frequency == .weekly && draft.repeatMode == .fixed {
                    WeekdayPicker(selection: $draft.repeatWeekdays, fallback: DateContext.trackerCalendar.component(.weekday, from: draft.dueDate))
                }
                if frequency == .monthly && draft.repeatMode == .fixed {
                    Stepper(value: Binding(
                        get: { draft.repeatDayOfMonth ?? DateContext.trackerCalendar.component(.day, from: draft.dueDate) },
                        set: { draft.repeatDayOfMonth = $0 }
                    ), in: 1...31) {
                        LabeledContent("On day", value: "\(draft.repeatDayOfMonth ?? DateContext.trackerCalendar.component(.day, from: draft.dueDate))")
                    }
                }
            }

            if draft.repeatFrequency != nil {
                Toggle("End date", isOn: $draft.repeatHasEnd.animation())
                if draft.repeatHasEnd {
                    DatePicker("Ends", selection: $draft.repeatEnd, in: draft.dueDate..., displayedComponents: .date)
                }
            }
        } header: {
            Text("Repeat")
        } footer: {
            if let rule = draft.repeatRule {
                Text(footer(rule))
            }
        }
    }

    private func everyText(_ frequency: RecurrenceRule.Frequency) -> String {
        let unit = switch frequency {
        case .daily: "day"
        case .weekly: "week"
        case .monthly: "month"
        }
        return draft.repeatInterval == 1 ? unit : "\(draft.repeatInterval) \(unit)s"
    }

    private func footer(_ rule: RecurrenceRule) -> String {
        let summary = rule.summary(calendar: DateContext.trackerCalendar, anchor: draft.dueDate)
        let thresholds = HabitSettings.thresholds
        if rule.mode == .timesPerPeriod {
            let round = rule.frequency == .weekly ? "week" : "month"
            return "\(summary), on any days. Each \(round) with \(rule.timesPerPeriod) counts as one in a row: \(thresholds.badgeStreak) good \(round)s in a row earns a Habit badge."
        }
        if rule.isHabitEligible {
            return "\(summary). Complete it \(thresholds.badgeStreak) times in a row to earn a Habit badge."
        }
        return "\(summary). Tasks that repeat after completion can't be missed, so they don't earn Habit badges."
    }
}

/// Seven toggle buttons, Sunday-first or as the calendar says.
struct WeekdayPicker: View {
    @Binding var selection: Set<Int>
    /// Shown as selected when nothing is: the due date's weekday.
    let fallback: Int

    var body: some View {
        let calendar = DateContext.trackerCalendar
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        HStack(spacing: 4) {
            ForEach(order, id: \.self) { weekday in
                let isOn = selection.isEmpty ? weekday == fallback : selection.contains(weekday)
                Button {
                    var days: Set<Int> = selection.isEmpty ? [fallback] : selection
                    if days.contains(weekday) { days.remove(weekday) } else { days.insert(weekday) }
                    selection = days
                } label: {
                    Text(calendar.veryShortWeekdaySymbols[weekday - 1])
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(isOn ? Color.accentColor : Color.secondary.opacity(0.15), in: Circle())
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(calendar.weekdaySymbols[weekday - 1])
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}
