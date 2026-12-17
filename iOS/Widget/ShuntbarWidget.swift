import SwiftUI
import WidgetKit

@main
struct ShuntbarWidgetBundle: WidgetBundle {
    var body: some Widget {
        PoolWidget()
    }
}

struct PoolWidget: Widget {
    let kind = "PoolWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PoolTimelineProvider()) { entry in
            PoolWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Shunt Pool")
        .description("Usage of the shunt account pool.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct PoolWidgetView: View {
    let entry: PoolEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        PoolWidgetContent(entry: entry, family: family)
    }
}

/// Fetches once per timeline. WidgetKit asks again after
/// `PoolLoader.refreshInterval`; the app also reloads the timeline when the
/// settings change. There is no live polling.
struct PoolTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> PoolEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (PoolEntry) -> Void) {
        if context.isPreview {
            completion(.placeholder)
            return
        }
        Task {
            completion(await PoolLoader.entry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PoolEntry>) -> Void) {
        Task {
            let entry = await PoolLoader.entry()
            let next = entry.date.addingTimeInterval(PoolLoader.refreshInterval)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }
}
