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
            }

            if let frequency = draft.repeatFrequency {
                Stepper(value: $draft.repeatInterval, in: 1...30) {
                    LabeledContent("Every", value: everyText(frequency))
                }
                if frequency == .weekly {
                    WeekdayPicker(selection: $draft.repeatWeekdays, fallback: Calendar.current.component(.weekday, from: draft.dueDate))
                }
                if frequency == .monthly {
                    Stepper(value: Binding(
                        get: { draft.repeatDayOfMonth ?? Calendar.current.component(.day, from: draft.dueDate) },
                        set: { draft.repeatDayOfMonth = $0 }
                    ), in: 1...31) {
                        LabeledContent("On day", value: "\(draft.repeatDayOfMonth ?? Calendar.current.component(.day, from: draft.dueDate))")
                    }
                }
                Picker("Next one", selection: $draft.repeatMode) {
                    Text("On a schedule").tag(RecurrenceRule.Mode.fixed)
                    Text("After I complete it").tag(RecurrenceRule.Mode.afterCompletion)
                }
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
        let summary = rule.summary(calendar: .current, anchor: draft.dueDate)
        let thresholds = HabitSettings.thresholds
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
        let calendar = Calendar.current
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
