import SwiftUI

/// One city's hours around now, labeled on that city's own clock and shaded by day and night,
/// with a line at now and a playhead at the previewed moment. Display only: the scrubber next to
/// it moves the preview, and a drag here would fight the scrolling of the pane.
/// Every strip in a pane shares `halfSpan`, so their time axes line up down the column.
struct DayStrip: View {
    let now: Date
    let timeZone: TimeZone
    /// The previewed moment, nil in live time.
    let target: Date?
    /// Time shown either side of now.
    let halfSpan: TimeInterval
    let accent: Color

    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var colorScheme

    static let height: CGFloat = 34
    /// The bar is inset so the playhead can stand a little taller than it.
    private static let barInset: CGFloat = 4

    var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
        .frame(height: Self.height)
        // The city rows of the list say the same times in words.
        .accessibilityHidden(true)
    }

    /// Horizontal position of a moment; time runs toward the trailing edge, so the strip mirrors
    /// in right-to-left languages like the slider does.
    private func x(_ date: Date, width: CGFloat) -> CGFloat {
        let fraction = date.timeIntervalSince(now.addingTimeInterval(-halfSpan)) / (2 * halfSpan)
        return CGFloat(direction == .rightToLeft ? 1 - fraction : fraction) * width
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let start = now.addingTimeInterval(-halfSpan)
        let end = now.addingTimeInterval(halfSpan)
        let bar = CGRect(x: 0, y: Self.barInset, width: size.width, height: size.height - 2 * Self.barInset)

        // Hours, shaded by the same day/night rule as the sun and moon symbols.
        var cells = context
        cells.clip(to: Path(roundedRect: bar, cornerRadius: 7, style: .continuous))
        cells.fill(Path(bar), with: .color(Color(uiColor: .tertiarySystemFill)))
        var hours: [Date] = []
        var hour = TimeMath.topOfHour(start, in: timeZone)
        while hour < end {
            hours.append(hour)
            let next = hour.addingTimeInterval(3600)
            let x0 = x(max(hour, start), width: size.width), x1 = x(min(next, end), width: size.width)
            let cell = CGRect(x: min(x0, x1), y: bar.minY, width: abs(x1 - x0), height: bar.height)
            cells.fill(Path(cell), with: .color(TimeMath.isDaytime(hour, timeZone) ? dayFill : nightFill))
            hour = next
        }

        let center = x(now, width: size.width)
        let head = target.map { x($0, width: size.width) }

        // Hour labels sit on their tick; fewer of them as the strip narrows or its span grows.
        let hourWidth = size.width / CGFloat(2 * halfSpan / 3600)
        let stride = hourWidth >= 26 ? 1 : (hourWidth >= 14 ? 2 : (hourWidth >= 9 ? 3 : 6))
        for tick in hours where tick > start {
            let localHour = TimeMath.hour(tick, timeZone)
            let position = x(tick, width: size.width)
            if localHour == 0 {
                // Midnight: the date changes here.
                let line = CGRect(x: position - 0.5, y: bar.minY, width: 1, height: bar.height)
                cells.fill(Path(line), with: .color(.primary.opacity(0.35)))
            }
            guard localHour % stride == 0, position > 10, position < size.width - 10 else { continue }
            // A label under the now line or the playhead would be struck through.
            guard abs(position - center) > 9, head.map({ abs(position - $0) > 9 }) ?? true else { continue }
            let label = Text(TimeMath.hourTick(tick, timeZone))
                .font(.system(size: 10, weight: localHour == 0 ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(localHour == 0 ? Color.primary : Color.secondary)
            // Next to the midnight line rather than on it.
            let anchor: UnitPoint = localHour == 0 ? (direction == .rightToLeft ? .trailing : .leading) : .center
            let nudge: CGFloat = localHour == 0 ? (direction == .rightToLeft ? -3 : 3) : 0
            cells.draw(cells.resolve(label), at: CGPoint(x: position + nudge, y: bar.midY), anchor: anchor)
        }

        // Now, and the previewed moment when there is one.
        let nowLine = CGRect(x: center - 0.75, y: bar.minY, width: 1.5, height: bar.height)
        context.fill(Path(nowLine), with: .color(.primary.opacity(head == nil ? 0.85 : 0.3)))
        if let head {
            let playhead = CGRect(x: min(max(head, 1.5), size.width - 1.5) - 1.5, y: 0, width: 3, height: size.height)
            context.fill(Path(roundedRect: playhead, cornerRadius: 1.5), with: .color(accent))
        }
    }

    private var dayFill: Color { Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.16) }
    private var nightFill: Color { Color.indigo.opacity(colorScheme == .dark ? 0.30 : 0.14) }
}
