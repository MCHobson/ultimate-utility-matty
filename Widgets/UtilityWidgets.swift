import ShellCore
import SwiftUI
import WidgetKit

struct HeartbeatEntry: TimelineEntry {
    let date: Date
    let lastAppOpen: Date?
    let appGroupAvailable: Bool
}

struct HeartbeatProvider: TimelineProvider {
    func placeholder(in context: Context) -> HeartbeatEntry {
        HeartbeatEntry(date: Date(), lastAppOpen: Date(), appGroupAvailable: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (HeartbeatEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HeartbeatEntry>) -> Void) {
        completion(Timeline(entries: [currentEntry()], policy: .after(Date().addingTimeInterval(3600))))
    }

    private func currentEntry() -> HeartbeatEntry {
        let heartbeat = AppGroupHeartbeat.shared()
        return HeartbeatEntry(date: Date(), lastAppOpen: heartbeat?.lastAppOpen, appGroupAvailable: heartbeat != nil)
    }
}

struct HeartbeatWidgetView: View {
    let entry: HeartbeatEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("UTILITY")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Last opened")
                .font(.caption)
            if let lastAppOpen = entry.lastAppOpen {
                Text(lastAppOpen, format: .dateTime.hour().minute().second())
                    .font(.title3.monospacedDigit().weight(.semibold))
            } else {
                Text(entry.appGroupAvailable ? "Not yet" : "No shared data")
                    .font(.headline)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct HeartbeatWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HeartbeatWidget", provider: HeartbeatProvider()) { entry in
            HeartbeatWidgetView(entry: entry)
        }
        .configurationDisplayName("Utility check")
        .description("Shows when the app was last opened. Used to test shared storage.")
        .supportedFamilies([.systemSmall])
    }
}

@main
struct UtilityWidgetBundle: WidgetBundle {
    var body: some Widget {
        HeartbeatWidget()
    }
}
