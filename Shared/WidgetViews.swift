import SwiftUI
import WidgetKit

/// Everything a widget view needs to draw one moment. Shared so the app can render previews.
struct WidgetSnapshot {
    let now: Date
    let cities: [City]
    /// Home Screen preview target; nil means live time.
    let scrubTarget: Date?

    var displayDate: Date { scrubTarget ?? now }
    var isScrubbing: Bool { scrubTarget != nil }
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
    /// Inner padding for Home Screen widgets (system content margins are disabled).
    static let homePadding: CGFloat = 11
}

enum Palette {
    static let accent = Color.orange
    static let base = Color.blue
}

/// Root view that picks the layout for a family. `family` is passed in (not read from the
/// environment) so the app can render every layout for previews and snapshots.
struct WorldTimeWidgetView: View {
    let snapshot: WidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        Group {
            if snapshot.cities.isEmpty {
                EmptyWidgetView(family: family)
            } else {
                switch family {
                case .systemSmall: SmallWidgetView(snapshot: snapshot)
                case .systemMedium: GridWidgetView(snapshot: snapshot, columns: 2, showsHeader: false)
                case .systemLarge, .systemExtraLarge: GridWidgetView(snapshot: snapshot, columns: 2, showsHeader: true)
                case .accessoryRectangular: RectangularAccessoryView(snapshot: snapshot)
                case .accessoryCircular: CircularAccessoryView(snapshot: snapshot)
                case .accessoryInline: InlineAccessoryView(snapshot: snapshot)
                default: GridWidgetView(snapshot: snapshot, columns: 2, showsHeader: false)
                }
            }
        }
    }
}

struct EmptyWidgetView: View {
    let family: WidgetFamily
    var body: some View {
        if family == .accessoryInline {
            Text("Add cities in the app")
        } else {
            VStack(spacing: 4) {
                Image(systemName: "globe")
                Text("Add cities in the app")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

// MARK: Building blocks

struct DayNightIcon: View {
    let date: Date
    let tz: TimeZone
    var body: some View {
        // Multicolor renders the moon white, which vanishes on light backgrounds.
        if TimeMath.isDaytime(date, tz) {
            Image(systemName: "sun.max.fill")
                .symbolRenderingMode(.multicolor)
        } else {
            Image(systemName: "moon.stars.fill")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.indigo)
        }
    }
}

struct CityCard: View {
    let city: City
    let date: Date
    let now: Date
    let compact: Bool
    let highlighted: Bool

    var body: some View {
        let tz = city.timeZone
        let offset = TimeMath.dayOffset(date, tz, today: now)
        VStack(alignment: .leading, spacing: compact ? 0 : 2) {
            HStack(spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    Text(city.name)
                    Text(city.shortName)
                }
                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                .foregroundStyle(highlighted ? Palette.base : .secondary)
                .lineLimit(1)
                Spacer(minLength: 0)
                // Compact cards keep two lines so every card gets the same time size;
                // the day change moves into a "+1" badge next to the icon.
                if compact && offset != 0 {
                    Text(offset > 0 ? "+\(offset)" : "\(offset)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.base)
                }
                DayNightIcon(date: date, tz: tz)
                    .font(.system(size: compact ? 11 : 13))
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(TimeMath.clock(date, tz))
                    .font(.system(size: compact ? 22 : 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(TimeMath.meridiem(date, tz))
                    .font(.system(size: compact ? 9 : 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            if !compact {
                Text(dayText(offset))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(offset == 0 ? Color.secondary : Palette.base)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, compact ? 5 : 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.fill.tertiary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(highlighted ? Palette.base : .clear, lineWidth: 1.5)
        )
    }

    private func dayText(_ offset: Int) -> String {
        offset == 0 ? TimeMath.dayLabel(0) : "\(TimeMath.dayLabel(offset)) \(offset > 0 ? "+" : "")\(offset)"
    }
}

/// Header shown on scrubbed widgets so a preview never looks like live time.
struct ScrubBadge: View {
    let snapshot: WidgetSnapshot
    var showsDay = true
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "clock.arrow.circlepath")
            Text(previewText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(Palette.accent)
    }

    /// Local target time, plus the day when it is not today: "01:00 · Tomorrow".
    private var previewText: String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: snapshot.now),
                                      to: cal.startOfDay(for: snapshot.displayDate)).day ?? 0
        let time = TimeMath.shortTime(snapshot.displayDate, .current)
        return days == 0 || !showsDay ? time : "\(time) · \(TimeMath.dayLabel(days))"
    }
}

struct NowButton: View {
    var body: some View {
        Button(intent: ResetScrubIntent()) {
            Text("Now")
                .font(.system(size: 10, weight: .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Palette.accent.opacity(0.18)))
                .foregroundStyle(Palette.accent)
        }
        .buttonStyle(.plain)
    }
}

/// Tappable hour strip: 12 stops, every 2 hours from the current hour (local time).
struct HourStrip: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let start = TimeMath.topOfHour(snapshot.now)
        let stops = (0..<12).map { start.addingTimeInterval(TimeInterval($0) * 2 * 3600) }
        let selected = snapshot.scrubTarget.map { TimeMath.topOfHour($0) } ?? start
        HStack(spacing: 0) {
            ForEach(stops, id: \.self) { stop in
                let isSelected = abs(stop.timeIntervalSince(selected)) < 1
                Button(intent: SetScrubTimeIntent(target: stop)) {
                    VStack(spacing: 2) {
                        Text(TimeMath.hourTick(stop))
                            .font(.system(size: 9, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? Palette.accent : .secondary)
                            .monospacedDigit()
                        Circle()
                            .fill(isSelected ? Palette.accent : Color.secondary.opacity(0.45))
                            .frame(width: isSelected ? 8 : 5, height: isSelected ? 8 : 5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(alignment: .bottom) {
            Capsule()
                .fill(Palette.accent.opacity(0.25))
                .frame(height: 2)
                .padding(.bottom, 3)
                .padding(.horizontal, 10)
        }
    }
}

// MARK: Home Screen layouts

struct SmallWidgetView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(snapshot.cities.enumerated()), id: \.element.id) { index, city in
                CityCard(city: city, date: snapshot.displayDate, now: snapshot.now, compact: true, highlighted: index == 0)
            }
            HStack(spacing: 6) {
                stepButton(-1, symbol: "chevron.left")
                Group {
                    if snapshot.isScrubbing {
                        Button(intent: ResetScrubIntent()) { ScrubBadge(snapshot: snapshot, showsDay: false) }
                            .buttonStyle(.plain)
                    } else {
                        Text("Now").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                stepButton(1, symbol: "chevron.right")
            }
            .frame(height: 22)
        }
    }

    private func stepButton(_ hours: Int, symbol: String) -> some View {
        Button(intent: ShiftHoursIntent(hours: hours)) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 28, height: 22)
                .background(Capsule().fill(Palette.accent.opacity(0.18)))
                .foregroundStyle(Palette.accent)
        }
        .buttonStyle(.plain)
    }
}

struct GridWidgetView: View {
    let snapshot: WidgetSnapshot
    let columns: Int
    let showsHeader: Bool

    var body: some View {
        VStack(spacing: 6) {
            if showsHeader || snapshot.isScrubbing {
                HStack {
                    if snapshot.isScrubbing {
                        ScrubBadge(snapshot: snapshot)
                    } else {
                        Text("World Time")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.accent)
                    }
                    Spacer()
                    if snapshot.isScrubbing { NowButton() }
                }
                .frame(height: 16)
            }
            // A single city fills the width instead of leaving an empty half.
            let columns = min(columns, max(snapshot.cities.count, 1))
            let rows = stride(from: 0, to: snapshot.cities.count, by: columns).map {
                Array(snapshot.cities[$0..<min($0 + columns, snapshot.cities.count)])
            }
            VStack(spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    HStack(spacing: 6) {
                        ForEach(Array(row.enumerated()), id: \.element.id) { colIndex, city in
                            CityCard(
                                city: city,
                                date: snapshot.displayDate,
                                now: snapshot.now,
                                compact: !showsHeader,
                                highlighted: rowIndex == 0 && colIndex == 0
                            )
                        }
                        if row.count < columns {
                            ForEach(0..<(columns - row.count), id: \.self) { _ in Color.clear }
                        }
                    }
                }
            }
            HourStrip(snapshot: snapshot)
        }
    }
}

// MARK: Lock Screen layouts (always live time, display only)

struct RectangularAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(snapshot.cities) { city in
                let tz = city.timeZone
                let offset = TimeMath.dayOffset(snapshot.now, tz, today: snapshot.now)
                HStack(spacing: 4) {
                    Image(systemName: TimeMath.isDaytime(snapshot.now, tz) ? "sun.max.fill" : "moon.fill")
                        .font(.system(size: 10))
                        .frame(width: 12)
                    Text(city.shortName)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if offset != 0 {
                        Text(offset > 0 ? "+\(offset)" : "\(offset)")
                            .font(.system(size: 10, weight: .bold))
                    }
                    Text(TimeMath.shortTime(snapshot.now, tz))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .widgetAccentable()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct CircularAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let city = snapshot.cities[0]
        let tz = city.timeZone
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(city.shortName)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(TimeMath.clock(snapshot.now, tz))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                Image(systemName: TimeMath.isDaytime(snapshot.now, tz) ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 8))
            }
            .padding(4)
        }
    }
}

struct InlineAccessoryView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        let parts = snapshot.cities.map { city in
            "\(city.shortName) \(TimeMath.shortTime(snapshot.now, city.timeZone))"
        }
        Text(parts.joined(separator: " · "))
    }
}
