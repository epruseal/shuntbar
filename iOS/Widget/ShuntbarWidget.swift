import OSLog
import SwiftUI
import WidgetKit

/// Records each timeline fetch outcome. It logs counts and error text only,
/// never the host or the token.
private let log = Logger(subsystem: "dev.shuntbar.ios", category: "widget")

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
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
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
            Self.record(entry, family: context.family)
            let next = entry.date.addingTimeInterval(PoolLoader.refreshInterval)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    private static func record(_ entry: PoolEntry, family: WidgetFamily) {
        switch entry.content {
        case .loaded(let pool):
            let accounts = pool.providers.reduce(0) { $0 + $1.accounts.count }
            log.notice("timeline \(String(describing: family), privacy: .public): loaded \(pool.providers.count, privacy: .public) providers, \(accounts, privacy: .public) accounts")
        case .failed(let message):
            log.error("timeline \(String(describing: family), privacy: .public): failed: \(message, privacy: .public)")
        case .unconfigured:
            log.notice("timeline \(String(describing: family), privacy: .public): unconfigured")
        }
    }
}
