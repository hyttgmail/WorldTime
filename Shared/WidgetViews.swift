import SwiftUI
import WidgetKit

/// Everything a widget view needs to draw one moment. Shared so the app can render previews.
struct WidgetSnapshot {
    let now: Date
    let cities: [City]
    /// Home Screen preview target; nil means live time.
    let scrubTarget: Date?
    /// The anchor city chosen in the app or a widget, see `SharedStore.anchorID`.
    var anchorID: String? = nil

    var displayDate: Date { scrubTarget ?? now }
    var isScrubbing: Bool { scrubTarget != nil }

    /// The anchor as far as this widget can honour it: it must be one of the cities shown here,
    /// or the hour labels would follow a clock the widget does not show; and it must be a whole
    /// number of hours from the device, because the stops are whole device hours and "9" under a
    /// stop that is 9:30 there would be wrong.
    var anchor: City? {
        guard let city = cities.first(where: { $0.id == anchorID }), !city.isLocal else { return nil }
        let gap = city.timeZone.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)
        return gap % 3600 == 0 ? city : nil
    }

    /// The clock the hour strip and the Preview header are read on.
    var stripZone: TimeZone { anchor?.timeZone ?? .current }
}

extension WidgetFamily {
    var isAccessory: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return true
        default: return false
        }
    }
}

enum WidgetMetrics {
    /// Inner padding for Home Screen widgets. HIG: 16 pt by default, ~11 pt for dense layouts;
    /// 12 pt leaves room for four cities plus the hour strip in a medium widget.
    static let homePadding: CGFloat = 12
}

/// Root view that picks the layout for a family. `family` is passed in (not read from the
/// environment) so the app can render every layout for previews and snapshots.
struct WorldTimeWidgetView: View {
    let snapshot: WidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        if snapshot.cities.isEmpty {
            EmptyWidgetView(family: family)
        } else {
            switch family {
            case .systemSmall: SmallWidgetView(snapshot: snapshot)
            case .systemMedium: GridWidgetView(snapshot: snapshot, isLarge: false)
            case .systemLarge: GridWidgetView(snapshot: snapshot, isLarge: true)
            case .systemExtraLarge: GridWidgetView(snapshot: snapshot, isLarge: true, isWide: true)
            case .accessoryRectangular: RectangularAccessoryView(snapshot: snapshot)
            case .accessoryCircular: CircularAccessoryView(snapshot: snapshot)
            case .accessoryInline: InlineAccessoryView(snapshot: snapshot)
            default: GridWidgetView(snapshot: snapshot, isLarge: false)
            }
        }
    }
}

struct EmptyWidgetView: View {
    let family: WidgetFamily
    var body: some View {
        if family == .accessoryInline {
            Label("Add cities in the app", systemImage: "globe")
        } else {
            VStack(spacing: 4) {
                Image(systemName: "globe").font(.title3)
                Text("Add cities in the app")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: Building blocks

/// Sun or moon. Full color only in full-color mode; tinted, clear and Lock Screen
/// renderings get a monochrome symbol, so the shape alone carries the meaning.
struct DayNightSymbol: View {
    let date: Date
    let tz: TimeZone
    /// At full strength rather than dimmed, where there is no colour to carry it (Lock Screen).
    var prominent = false
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let day = TimeMath.isDaytime(date, tz)
        Image(systemName: day ? "sun.max.fill" : "moon.fill")
            .foregroundStyle(mode == .fullColor ? (day ? Color.orange : Color.indigo) : (prominent ? Color.primary : Color.secondary))
            .accessibilityLabel(Text(day ? "Daytime" : "Night"))
    }
}

/// "9:41" with a smaller "AM"; just "21:41" in 24-hour locales.
struct TimeText: View {
    let date: Date
    let tz: TimeZone
    let size: CGFloat

    var body: some View {
        let meridiem = TimeMath.meridiem(date, tz)
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(TimeMath.clock(date, tz))
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .monospacedDigit()
            if !meridiem.isEmpty {
                Text(meridiem)
                    .font(.system(size: max(11, size * 0.42), weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

func dayBadge(_ offset: Int) -> String { TimeMath.signed(offset) }

/// One city in a Home Screen widget: a caption line (symbol, name, day change) over the time.
struct CityCell: View {
    let city: City
    let date: Date
    let now: Date
    let timeSize: CGFloat
    /// Adds "Today, +8h" under the time; used when a widget shows a single city.
    var showsDetail = false
    /// Marks the city whose clock the hour strip follows.
    var isAnchor = false
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let tz = city.timeZone
        let offset = TimeMath.dayOffset(date, tz, today: now)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if AppSettings.showsDayNight {
                    DayNightSymbol(date: date, tz: tz)
                        .font(.system(size: 11, weight: .semibold))
                }
                ViewThatFits(in: .horizontal) {
                    Text(city.name)
                    Text(city.shortName)
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                if offset != 0 {
                    Text(dayBadge(offset))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text(TimeMath.dayLabel(offset)))
                }
                if isAnchor {
                    Circle()
                        .frame(width: 5, height: 5)
                        .foregroundStyle(mode == .fullColor ? Palette.accent : Color.primary)
                        .widgetAccentable()
                        .accessibilityHidden(true)
                }
            }
            TimeText(date: date, tz: tz, size: timeSize)
                .widgetAccentable()
            if showsDetail {
                detail(offset: offset, tz: tz)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Today, +8h"; the local city shows its zone name, in the short form where the full one does not fit.
    @ViewBuilder private func detail(offset: Int, tz: TimeZone) -> some View {
        let day = TimeMath.dayLabel(offset)
        if city.isLocal {
            ViewThatFits(in: .horizontal) {
                Text(TimeMath.dayAndZone(day, TimeMath.zoneName(tz, at: date)))
                Text(TimeMath.dayAndZone(day, TimeMath.zoneName(tz, at: date, short: true)))
            }
        } else {
            Text(TimeMath.dayAndZone(day, TimeMath.offsetLabel(date, tz)))
        }
    }
}

/// Header shown while previewing, so a preview never reads as live time.
struct PreviewHeader: View {
    let snapshot: WidgetSnapshot
    var showsDay = true
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        HStack(spacing: 6) {
            Label {
                Text(previewText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } icon: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(mode == .fullColor ? Palette.accent : Color.primary)
            .widgetAccentable()
            Spacer(minLength: 4)
            NowButton()
        }
    }

    /// "Preview 23:00 · Tomorrow"
    private var previewText: String {
        // On the same clock as the hour strip below it, so the selected stop and this time agree.
        let zone = snapshot.stripZone
        let days = TimeMath.dayOffset(snapshot.displayDate, zone, today: snapshot.now)
        let time = TimeMath.shortTime(snapshot.displayDate, zone)
        let preview = String(localized: "Preview \(time)")
        return days == 0 || !showsDay ? preview : "\(preview) · \(TimeMath.dayLabel(days))"
    }
}

struct NowButton: View {
    var body: some View {
        Button(intent: ResetScrubIntent()) {
            Text("Now")
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Capsule().fill(.fill.secondary))
        }
        .buttonStyle(.plain)
    }
}

/// Twelve tappable stops, every 2 hours from the current local hour. The selected stop is a
/// filled capsule in full color and an outlined capsule in tinted/clear modes.
struct HourStrip: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let start = TimeMath.topOfHour(snapshot.now)
        let stops = (0..<12).map { start.addingTimeInterval(TimeInterval($0) * 2 * 3600) }
        // A preview set in the app can be a past or an off-the-hour time: then no stop is selected
        // and the Preview header alone says what is shown.
        let selected = snapshot.scrubTarget ?? start
        HStack(spacing: 0) {
            ForEach(stops, id: \.self) { stop in
                let isSelected = abs(stop.timeIntervalSince(selected)) < 1
                Button(intent: SetScrubTimeIntent(target: stop)) {
                    Text(TimeMath.hourTick(stop, snapshot.stripZone))
                        .font(.system(size: 11, weight: isSelected ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? selectedText : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 22)
                        .background {
                            if isSelected { selectionShape }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(Capsule().fill(.fill.quaternary))
    }

    private var selectedText: Color { mode == .fullColor ? .white : .primary }

    @ViewBuilder private var selectionShape: some View {
        if mode == .fullColor {
            Capsule().fill(Palette.accent)
        } else {
            Capsule().strokeBorder(Color.primary, lineWidth: 1.5).widgetAccentable()
        }
    }
}

// MARK: Home Screen layouts

struct SmallWidgetView: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let single = snapshot.cities.count == 1
        VStack(alignment: .leading, spacing: 6) {
            ForEach(snapshot.cities) { city in
                CityCell(city: city, date: snapshot.displayDate, now: snapshot.now, timeSize: single ? 38 : 26, showsDetail: single)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                // Backward/forward, not left/right: the row and its arrows mirror in right-to-left languages.
                stepButton(-1, symbol: "chevron.backward", label: "Earlier")
                Group {
                    if snapshot.isScrubbing {
                        Button(intent: ResetScrubIntent()) {
                            Label(TimeMath.shortTime(snapshot.displayDate, .current), systemImage: "clock.arrow.circlepath")
                                .labelStyle(.titleAndIcon)
                                .foregroundStyle(mode == .fullColor ? Palette.accent : Color.primary)
                                .widgetAccentable()
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("Now").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                stepButton(1, symbol: "chevron.forward", label: "Later")
            }
        }
    }

    private func stepButton(_ hours: Int, symbol: String, label: LocalizedStringKey) -> some View {
        Button(intent: ShiftHoursIntent(hours: hours)) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 26)
                .background(Circle().fill(.fill.secondary))
                .foregroundStyle(mode == .fullColor ? Palette.accent : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

struct GridWidgetView: View {
    let snapshot: WidgetSnapshot
    let isLarge: Bool
    /// The extra-large widget of iPad: twice the width of the large one.
    var isWide = false
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let cities = snapshot.cities
        // A single city fills the width; otherwise two columns, or up to four in the wide widget.
        let columns = cities.count == 1 ? 1 : (isWide ? min(4, cities.count) : 2)
        let rows = stride(from: 0, to: cities.count, by: columns).map {
            Array(cities[$0..<min($0 + columns, cities.count)])
        }
        let timeSize: CGFloat = cities.count == 1 ? 44 : (isWide ? 44 : (isLarge ? 30 : (snapshot.isScrubbing ? 21 : 24)))
        VStack(alignment: .leading, spacing: isLarge ? 10 : 6) {
            if snapshot.isScrubbing {
                PreviewHeader(snapshot: snapshot)
            } else if isLarge {
                Label(AppName.title, systemImage: "globe")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(mode == .fullColor ? Palette.accent : Color.secondary)
                    .widgetAccentable()
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: isWide ? 24 : (isLarge ? 18 : (snapshot.isScrubbing ? 3 : 6))) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(row) { city in
                            cell(city, timeSize: timeSize)
                        }
                        // Empty cells keep a short last row on the columns of the rows above.
                        ForEach(row.count..<columns, id: \.self) { _ in
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            HourStrip(snapshot: snapshot)
        }
    }

    /// With several cities, tapping one makes it the anchor of the hour strip.
    @ViewBuilder private func cell(_ city: City, timeSize: CGFloat) -> some View {
        let single = snapshot.cities.count == 1
        // The wide widget has the height for the day and time difference under every city.
        let content = CityCell(city: city, date: snapshot.displayDate, now: snapshot.now, timeSize: timeSize,
                               showsDetail: single || isWide, isAnchor: snapshot.anchor?.id == city.id)
        if single {
            content
        } else {
            Button(intent: ToggleAnchorIntent(cityID: city.id)) { content }
                .buttonStyle(.plain)
        }
    }
}

// MARK: Lock Screen layouts (always live time, display only)

struct RectangularAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if snapshot.cities.count == 1, let city = snapshot.cities.first {
            single(city)
        } else {
            list
        }
    }

    /// One city: name on top, the time as large as the slot allows.
    private func single(_ city: City) -> some View {
        let tz = city.timeZone
        let offset = TimeMath.dayOffset(snapshot.now, tz, today: snapshot.now)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if AppSettings.showsDayNight { DayNightSymbol(date: snapshot.now, tz: tz) }
                ViewThatFits(in: .horizontal) {
                    Text(city.name)
                    Text(city.shortName)
                }
                .lineLimit(1)
                if offset != 0 { Text(dayBadge(offset)) }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.secondary)
            TimeText(date: snapshot.now, tz: tz, size: 34)
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// Two or three cities, one per row. The large form first: names and times at full strength
    /// in the plain system face, the sizes the Lock Screen is easy to read at. If any row is too
    /// wide for the slot at that size (a 12-hour time with a long marker beside a four-character
    /// name), every row takes the compact form together, so rows never differ in size and
    /// nothing is cut off.
    private var list: some View {
        ViewThatFits(in: .horizontal) {
            largeRows
            compactRows
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var largeRows: some View {
        VStack(alignment: .leading, spacing: snapshot.cities.count >= 3 ? 3.5 : 6) {
            ForEach(snapshot.cities) { city in
                let tz = city.timeZone
                let offset = TimeMath.dayOffset(snapshot.now, tz, today: snapshot.now)
                let meridiem = TimeMath.meridiem(snapshot.now, tz)
                // No stack spacing: it would also be added on both sides of the spacer, and those
                // few points decide whether a four-character name with a day badge still fits.
                HStack(spacing: 0) {
                    if AppSettings.showsDayNight {
                        DayNightSymbol(date: snapshot.now, tz: tz, prominent: true)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 16)
                            .padding(.trailing, 6)
                    }
                    Text(city.shortName)
                        .font(.system(size: 15.5, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        if offset != 0 {
                            Text(dayBadge(offset))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .baselineOffset(3)
                        }
                        Text(TimeMath.clock(snapshot.now, tz))
                            .font(.system(size: 16.5, weight: .medium))
                            .widgetAccentable()
                        if !meridiem.isEmpty {
                            Text(meridiem)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .monospacedDigit()
                    .lineLimit(1)
                }
            }
        }
    }

    private var compactRows: some View {
        let rowFont: CGFloat = snapshot.cities.count >= 3 ? 14 : 16
        return VStack(alignment: .leading, spacing: snapshot.cities.count >= 3 ? 0 : 3) {
            ForEach(snapshot.cities) { city in
                let tz = city.timeZone
                let offset = TimeMath.dayOffset(snapshot.now, tz, today: snapshot.now)
                HStack(spacing: 4) {
                    if AppSettings.showsDayNight {
                        DayNightSymbol(date: snapshot.now, tz: tz)
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 13)
                    }
                    Text(city.shortName)
                        .font(.system(size: rowFont - 1, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if offset != 0 {
                        Text(dayBadge(offset))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Text(TimeMath.shortTime(snapshot.now, tz))
                        .font(.system(size: rowFont, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .widgetAccentable()
                }
            }
        }
    }
}

struct CircularAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let city = snapshot.cities[0]
        let tz = city.timeZone
        let offset = TimeMath.dayOffset(snapshot.now, tz, today: snapshot.now)
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -1) {
                Text(city.shortName)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(TimeMath.clock(snapshot.now, tz))
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                Group {
                    if offset != 0 {
                        Text(dayBadge(offset))
                    } else if AppSettings.showsDayNight {
                        DayNightSymbol(date: snapshot.now, tz: tz)
                    }
                }
                .font(.system(size: 11, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 6)
        }
    }
}

struct InlineAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        // No icon: the inline slot is narrow and two cities need every point. Two 12-hour times with
        // "上午"/"오후" or a translated "Local" can still be too wide, so the labels shorten until the
        // line fits: codes for the cities, then "LOC" for Local too. If nothing fits, the system
        // truncates the last option, which keeps both cities and the readable Local label.
        let cityCodes = line { $0.isLocal ? $0.shortName : $0.code }
        ViewThatFits(in: .horizontal) {
            Text(line { $0.shortName })
            Text(cityCodes)
            Text(line { $0.code })
            Text(cityCodes)
        }
    }

    private func line(label: (City) -> String) -> String {
        snapshot.cities
            .map { "\(label($0)) \(TimeMath.shortTime(snapshot.now, $0.timeZone))" }
            .joined(separator: " · ")
    }
}
