import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The Lock Screen banner and Dynamic Island: up to four cities in live time, with buttons to
/// look an hour earlier or later.
///
/// Live times are `Text(.currentDate, format:)` with seconds. Checked on a locked iPhone
/// (2026-11-26): that text keeps the right time with no update from the app, while the same text
/// formatted to hours and minutes stays on the minute it was drawn in. It takes its time zone
/// from the environment and ignores the one in the format style. Hence iOS 18, and no sun or
/// moon and no day badge here: nothing would redraw them when they change.
@available(iOS 18.0, *)
struct ClockLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ClockActivityAttributes.self) { context in
            ClockBanner(state: context.state, isStale: context.isStale)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        } dynamicIsland: { context in
            let state = context.state
            let target = state.preview(isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ClockBanner(state: state, isStale: context.isStale)
                        .padding(.horizontal, 4)
                }
            } compactLeading: {
                // The compact island is also what the Mac shows in its menu bar.
                if let city = state.cities.first {
                    Text(city.shortName)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(state.accentColor)
                        .lineLimit(1)
                }
            } compactTrailing: {
                if let city = state.cities.first {
                    CompactTime(city: city, target: target, locale: state.locale)
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(target == nil ? Color.primary : state.accentColor)
                }
            } minimal: {
                Image(systemName: "globe")
                    .foregroundStyle(state.accentColor)
            }
            .keylineTint(state.accentColor)
        }
    }
}

extension ClockActivityAttributes.ContentState {
    var locale: Locale { Locale(identifier: localeID) }
    var accentColor: Color { (AppSettings.Accent(rawValue: accent) ?? .orange).color }
}

/// One city's time: advancing by itself in live time, a fixed hour and minute in a preview.
@available(iOS 18.0, *)
private struct ClockTime: View {
    let timeZone: TimeZone
    let target: Date?
    let locale: Locale

    var body: some View {
        Group {
            if let target {
                Text(target, format: style.hour().minute())
            } else {
                Text(.currentDate, format: style.hour().minute().second())
            }
        }
        // The live text reads the zone and the hour cycle here; a fixed one reads them from the style.
        .environment(\.timeZone, timeZone)
        .environment(\.locale, locale)
        .lineLimit(1)
    }

    private var style: Date.FormatStyle {
        var style = Date.FormatStyle(locale: locale)
        style.timeZone = timeZone
        return style
    }
}

/// The first city's time in the compact island. Live text lays itself out about twice as wide as
/// what it draws (seen in the simulator, and in the Mac's menu bar, 2026-11-26), and the island,
/// which stays symmetric, grew to nearly the width of the screen. A fixed text of the same form,
/// hidden, sets the width instead.
@available(iOS 18.0, *)
private struct CompactTime: View {
    let city: ClockActivityAttributes.ContentState.Entry
    let target: Date?
    let locale: Locale

    var body: some View {
        let time = ClockTime(timeZone: city.timeZone, target: target, locale: locale)
        if target == nil {
            Text(verbatim: widest)
                .hidden()
                .overlay(alignment: .trailing) { time.multilineTextAlignment(.trailing) }
        } else {
            time
        }
    }

    /// 22:22:22 in this locale's form: a two-digit hour, and in a 12-hour locale the later day
    /// period. Digits are monospaced here, so any time of that shape is as wide.
    private var widest: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let date = calendar.date(bySettingHour: 22, minute: 22, second: 22, of: .now) ?? .now
        var style = Date.FormatStyle(locale: locale)
        style.timeZone = city.timeZone
        return date.formatted(style.hour().minute().second())
    }
}

@available(iOS 18.0, *)
private struct ClockBanner: View {
    let state: ClockActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        let target = state.preview(isStale: isStale)
        VStack(alignment: .leading, spacing: 8) {
            if state.cities.isEmpty {
                Text("Add cities in the app")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                cityGrid(target: target)
            }
            // Below the cities, as in the app's panel: one row, so the banner keeps its height
            // under the Lock Screen's limit. "Back to Now" where it fits, else "Now".
            ViewThatFits(in: .horizontal) {
                controls(target: target, backToNow: Text("Back to Now"))
                controls(target: target, backToNow: Text("Now"))
            }
        }
    }

    private func controls(target: Date?, backToNow: Text) -> some View {
        HStack(spacing: 8) {
            header(target: target)
            Spacer(minLength: 4)
            if target != nil {
                Button(intent: ClockActivityNowIntent()) { pill(backToNow, prominent: true) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Back to Now"))
            }
            // Earlier, then later: the pair mirrors in right-to-left languages.
            stepButton(-1)
            stepButton(1)
        }
    }

    /// "Preview 23:00", on the device's own clock, so a preview never reads as live time.
    @ViewBuilder private func header(target: Date?) -> some View {
        if let target {
            let time = target.formatted(Date.FormatStyle(locale: state.locale).hour().minute())
            Label {
                Text("Preview \(time)").monospacedDigit()
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(state.accentColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            Label(AppName.title, systemImage: "globe")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func stepButton(_ hours: Int) -> some View {
        let now = Date()
        return Button(intent: ClockActivityShiftIntent(hours: hours)) {
            pill(Text(TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(TimeInterval(hours) * 3600))).monospacedDigit(), prominent: false)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(hours < 0 ? "Earlier" : "Later"))
    }

    /// The app's buttons in small: steps tinted with the accent, back-to-now filled with it.
    private func pill(_ text: Text, prominent: Bool) -> some View {
        text
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(prominent ? Color.white : state.accentColor)
            .padding(.horizontal, 12)
            .frame(minHeight: 28)
            .background(Capsule().fill(prominent ? state.accentColor : state.accentColor.opacity(0.22)))
    }

    /// Two columns, so four cities take two rows and the banner stays under the Lock Screen's
    /// height limit; a single city gets the width to itself.
    private func cityGrid(target: Date?) -> some View {
        let columns = state.cities.count == 1 ? 1 : 2
        let rows = stride(from: 0, to: state.cities.count, by: columns).map {
            Array(state.cities[$0..<min($0 + columns, state.cities.count)])
        }
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(row) { city in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(city.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            ClockTime(timeZone: city.timeZone, target: target, locale: state.locale)
                                .font(.system(size: 22, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .minimumScaleFactor(0.6)
                                .foregroundStyle(target == nil ? Color.primary : state.accentColor)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(row.count..<columns, id: \.self) { _ in
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    }
                }
            }
        }
    }
}
