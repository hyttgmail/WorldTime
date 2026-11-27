import SwiftUI
import WidgetKit

struct WorldTimeEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let family: WidgetFamily
}

struct WorldTimeProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WorldTimeEntry {
        entry(at: .now, family: context.family, configured: nil, scrub: nil)
    }

    func snapshot(for configuration: SelectCitiesIntent, in context: Context) async -> WorldTimeEntry {
        entry(at: .now, family: context.family, configured: configuration.cities, scrub: nil)
    }

    /// One entry per minute for the next hour. Home Screen entries carry the scrub until it
    /// expires, then fall back to live time; Lock Screen entries are always live.
    func timeline(for configuration: SelectCitiesIntent, in context: Context) async -> Timeline<WorldTimeEntry> {
        let start = TimeMath.topOfMinute(.now)
        let isLockScreen = context.family.isAccessory
        let scrub = isLockScreen ? nil : SharedStore.scrub(at: .now)
        let entries = (0..<60).map { minute -> WorldTimeEntry in
            let date = start.addingTimeInterval(TimeInterval(minute) * 60)
            let activeScrub = (scrub.map { $0.expires > date } ?? false) ? scrub : nil
            return entry(at: date, family: context.family, configured: configuration.cities, scrub: activeScrub)
        }
        return Timeline(entries: entries, policy: .atEnd)
    }

    private func entry(at date: Date, family: WidgetFamily, configured: [CityEntity]?, scrub: SharedStore.Scrub?) -> WorldTimeEntry {
        let cities = WidgetLimits.cities(for: family, configured: configured)
        return WorldTimeEntry(
            date: date,
            snapshot: WidgetSnapshot(now: date, cities: cities, scrubTarget: scrub?.target, anchorID: SharedStore.anchorID),
            family: family
        )
    }
}

struct WorldTimeWidgetEntryView: View {
    let entry: WorldTimeEntry

    var body: some View {
        WorldTimeWidgetView(snapshot: entry.snapshot, family: entry.family)
            .padding(entry.family.isAccessory ? 0 : WidgetMetrics.homePadding)
            .containerBackground(for: .widget) {
                if entry.family.isAccessory {
                    Color.clear
                } else {
                    Color(uiColor: .systemBackground)
                }
            }
    }
}

struct WorldTimeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: SharedStore.widgetKind,
            intent: SelectCitiesIntent.self,
            provider: WorldTimeProvider()
        ) { entry in
            WorldTimeWidgetEntryView(entry: entry)
        }
        .configurationDisplayName(AppName.title)
        .description("Compare cities at a glance. Tap an hour to preview it.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
            .accessoryRectangular, .accessoryCircular, .accessoryInline,
        ])
        .contentMarginsDisabled()
    }
}

@main
struct WorldTimeWidgetBundle: WidgetBundle {
    var body: some Widget {
        WorldTimeWidget()
        if #available(iOS 18.0, *) {
            ClockLiveActivity()
        }
    }
}
