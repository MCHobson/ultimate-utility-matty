import SwiftData
import SwiftUI
import TrackerCore

/// Shown above the tab bar on every tracker screen while a timer runs.
struct RunningTimerBar: View {
    @Query(filter: #Predicate<TimeEntry> { $0.end == nil }, sort: \TimeEntry.start, order: .reverse)
    private var running: [TimeEntry]
    @State private var editing: TimeEntry?

    var body: some View {
        if let entry = running.first {
            TimelineView(.periodic(from: entry.start, by: 1)) { timeline in
                let elapsed = timeline.date.timeIntervalSince(entry.start)
                let forgotten = TimerRules.looksForgotten(entry.snapshot, now: timeline.date)
                HStack(spacing: 12) {
                    Image(systemName: "timer")
                        .foregroundStyle(forgotten ? .orange : .accentColor)
                        .symbolEffect(.pulse, isActive: !forgotten)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.targetTitle)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Text(forgotten ? "Running \(DurationText.short(elapsed)) · forgot to stop?" : DurationText.clock(elapsed))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(forgotten ? .orange : .secondary)
                    }
                    Spacer()
                    if forgotten {
                        Button("Fix") { editing = entry }
                            .buttonStyle(.bordered)
                    }
                    Button("Stop") {
                        withAnimation(.snappy) { TimerActions.stop(entry) }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("timer.stop")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
                .overlay(alignment: .top) { Divider() }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("timer.bar")
                .accessibilityLabel("Timer running for \(entry.targetTitle)")
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .sheet(item: $editing) { entry in
                TimeEntryEditorView(target: .existing(entry))
            }
        }
    }
}
