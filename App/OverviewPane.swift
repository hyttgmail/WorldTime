import SwiftUI

/// The second column of a wide window (iPad, an iPhone on its side): the anchor city's time in
/// full, every city's day on one shared time axis, and the scrubber, which in a narrow window
/// floats over the bottom of the list instead.
struct OverviewPane: View {
    let now: Date
    @EnvironmentObject private var store: CityStore
    @EnvironmentObject private var scrub: ScrubModel
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// Width of the name column in front of the strips.
    private static let nameWidth: CGFloat = 76

    var body: some View {
        let target = scrub.target(at: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // An iPhone on its side has no height to spare for it.
                if verticalSizeClass != .compact { hero(date: target ?? now, isPreviewing: target != nil) }
                if !store.cities.isEmpty { strips(target: target) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .bottomBar {
            ScrubberPanel(now: now)
        }
    }

    /// The anchor city (local time without one): date, name and a large clock.
    private func hero(date: Date, isPreviewing: Bool) -> some View {
        let city = store.anchor ?? CityCatalog.local
        let tz = city.timeZone
        let day = TimeMath.dayLabel(TimeMath.dayOffset(date, tz, today: now))
        return VStack(alignment: .leading, spacing: 4) {
            Text(TimeMath.dayAndZone(day, TimeMath.shortDate(date, tz)))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(city.name)
                    .font(.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(TimeMath.clock(date, tz))
                        .font(.system(size: 56, weight: .light))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    let meridiem = TimeMath.meridiem(date, tz)
                    if !meridiem.isEmpty { Text(meridiem).font(.title3) }
                }
                .foregroundStyle(isPreviewing ? settings.accent.color : .primary)
                .lineLimit(1)
            }
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// One strip per city. Half a day either side of now, like the slider; a full day once the
    /// step buttons have taken the preview past that, so the playhead stays in view.
    private func strips(target: Date?) -> some View {
        let offset = abs(target?.timeIntervalSince(now) ?? 0)
        let halfSpan: TimeInterval = offset > TimeInterval(ScrubberPanel.sliderMinutes) * 60 ? 24 * 3600 : 12 * 3600
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(-halfSpan)))
                Spacer()
                Text("Now")
                Spacer()
                Text(TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(halfSpan)))
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.leading, Self.nameWidth + 8)
            .accessibilityHidden(true)
            ForEach(store.cities) { city in
                HStack(spacing: 8) {
                    Text(city.shortName)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(store.anchorID == city.id ? settings.accent.color : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: Self.nameWidth, alignment: .leading)
                    DayStrip(now: now, timeZone: city.timeZone, target: target, halfSpan: halfSpan, accent: settings.accent.color)
                }
            }
        }
    }
}
