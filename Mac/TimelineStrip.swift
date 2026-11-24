import SwiftUI

/// Geometry shared by every timeline in the window: 24 hours centered on now.
enum TimelineScale {
    /// Same range and step as the scrubber in the iOS app: 12 hours either side of now, 15 minutes.
    static let rangeMinutes = 12 * 60
    static let step = 15
    static let span = TimeInterval(2 * rangeMinutes * 60)

    /// Position of `date` along the strip, 0 at now − 12 hours and 1 at now + 12 hours.
    static func fraction(of date: Date, now: Date) -> Double {
        date.timeIntervalSince(now.addingTimeInterval(-span / 2)) / span
    }

    /// Fraction of the strip for a scrub offset.
    static func fraction(offsetMinutes: Int) -> Double {
        0.5 + Double(offsetMinutes) / Double(2 * TimelineScale.rangeMinutes)
    }

    /// Horizontal position for a fraction; time runs toward the trailing edge, so it is mirrored
    /// in right-to-left languages like a slider.
    static func x(_ fraction: Double, width: CGFloat, direction: LayoutDirection) -> CGFloat {
        CGFloat(direction == .rightToLeft ? 1 - fraction : fraction) * width
    }

    /// The fraction under a horizontal position: the inverse of `x`.
    static func fraction(atX x: CGFloat, width: CGFloat, direction: LayoutDirection) -> Double {
        guard width > 0 else { return 0.5 }
        let f = Double(x / width)
        return direction == .rightToLeft ? 1 - f : f
    }
}

/// Dragging or clicking anywhere on a timeline moves the previewed time there.
private struct ScrubGesture: ViewModifier {
    @EnvironmentObject private var model: WindowModel
    @Environment(\.layoutDirection) private var direction
    let width: CGFloat

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            // High priority: inside a list row a plain drag would start reordering the row.
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        model.scrub(toFraction: TimelineScale.fraction(atX: value.location.x, width: width, direction: direction))
                    }
            )
    }
}

/// One city's day around now, labeled in that city's own hours and shaded by day and night.
/// Every strip in the window shares the same time axis, so the playheads line up down the list.
struct TimelineStrip: View {
    let now: Date
    let timeZone: TimeZone
    let offsetMinutes: Int

    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var colorScheme

    static let height: CGFloat = 34
    /// The bar is inset so the playhead can stand a little taller than it.
    private static let barInset: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                draw(in: &context, size: size)
            }
            .modifier(ScrubGesture(width: proxy.size.width))
        }
        .frame(height: Self.height)
        // The scale above the list is the one adjustable element for assistive technologies.
        .accessibilityHidden(true)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let start = now.addingTimeInterval(-TimelineScale.span / 2)
        let end = now.addingTimeInterval(TimelineScale.span / 2)
        let bar = CGRect(x: 0, y: Self.barInset, width: size.width, height: size.height - 2 * Self.barInset)
        func x(_ date: Date) -> CGFloat {
            TimelineScale.x(TimelineScale.fraction(of: date, now: now), width: size.width, direction: direction)
        }

        // Hours, shaded by the same day/night rule as the sun and moon symbols.
        var cells = context
        cells.clip(to: Path(roundedRect: bar, cornerRadius: 7, style: .continuous))
        cells.fill(Path(bar), with: .color(Color(nsColor: .controlBackgroundColor)))
        var hours: [Date] = []
        var hour = TimeMath.topOfHour(start, in: timeZone)
        while hour < end {
            hours.append(hour)
            let next = hour.addingTimeInterval(3600)
            let x0 = x(max(hour, start)), x1 = x(min(next, end))
            let cell = CGRect(x: min(x0, x1), y: bar.minY, width: abs(x1 - x0), height: bar.height)
            cells.fill(Path(cell), with: .color(TimeMath.isDaytime(hour, timeZone) ? dayFill : nightFill))
            hour = next
        }

        let center = TimelineScale.x(0.5, width: size.width, direction: direction)
        let isPreviewing = offsetMinutes != 0
        let head = TimelineScale.x(TimelineScale.fraction(offsetMinutes: offsetMinutes), width: size.width, direction: direction)

        // Hour labels sit on their tick; fewer of them as the strip narrows.
        let hourWidth = size.width / 24
        let stride = hourWidth >= 26 ? 1 : (hourWidth >= 14 ? 2 : (hourWidth >= 9 ? 3 : 6))
        for tick in hours where tick > start {
            let localHour = TimeMath.hour(tick, timeZone)
            let position = x(tick)
            if localHour == 0 {
                // Midnight: the date changes here.
                let line = CGRect(x: position - 0.5, y: bar.minY, width: 1, height: bar.height)
                cells.fill(Path(line), with: .color(.primary.opacity(0.35)))
            }
            guard localHour % stride == 0, position > 10, position < size.width - 10 else { continue }
            // A label under the now line or the playhead would be struck through.
            guard abs(position - center) > 9, !isPreviewing || abs(position - head) > 9 else { continue }
            let label = Text(TimeMath.hourTick(tick, timeZone))
                .font(.system(size: 10, weight: localHour == 0 ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(localHour == 0 ? Color.primary : Color.secondary)
            // Next to the midnight line rather than on it.
            let anchor: UnitPoint = localHour == 0 ? (direction == .rightToLeft ? .trailing : .leading) : .center
            let nudge: CGFloat = localHour == 0 ? (direction == .rightToLeft ? -3 : 3) : 0
            cells.draw(cells.resolve(label), at: CGPoint(x: position + nudge, y: bar.midY), anchor: anchor)
        }

        // Now, and the previewed moment when it differs.
        let nowLine = CGRect(x: center - 0.75, y: bar.minY, width: 1.5, height: bar.height)
        context.fill(Path(nowLine), with: .color(.primary.opacity(isPreviewing ? 0.3 : 0.85)))
        if isPreviewing {
            let playhead = CGRect(x: head - 1.5, y: 0, width: 3, height: size.height)
            context.fill(Path(roundedRect: playhead, cornerRadius: 1.5), with: .color(Palette.accent))
        }
    }

    private var dayFill: Color { Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.16) }
    private var nightFill: Color { Color.indigo.opacity(colorScheme == .dark ? 0.30 : 0.14) }
}

/// The scale above the list: −12 hours, now and +12 hours, with the previewed offset riding on the
/// playhead. It is also the adjustable element that stands in for all the strips below it.
struct TimelineScaleHeader: View {
    let now: Date
    @EnvironmentObject private var model: WindowModel

    static let height: CGFloat = 22

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let target = now.addingTimeInterval(TimeInterval(model.offsetMinutes) * 60)
            // From the leading edge, which is what `position` counts from in either direction.
            let position = CGFloat(TimelineScale.fraction(offsetMinutes: model.offsetMinutes)) * width
            ZStack {
                HStack {
                    edgeLabel(now.addingTimeInterval(TimeInterval(-TimelineScale.rangeMinutes) * 60))
                    Spacer()
                    edgeLabel(now.addingTimeInterval(TimeInterval(TimelineScale.rangeMinutes) * 60))
                }
                // Hidden while the readout is close enough to cover them.
                .opacity(abs(model.offsetMinutes) > TimelineScale.rangeMinutes * 3 / 4 ? 0 : 1)
                Text(model.isPreviewing ? TimeMath.deltaLabel(from: now, to: target) : String(localized: "Now"))
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(model.isPreviewing ? Palette.accent : Color.primary)
                    .lineLimit(1)
                    .fixedSize()
                    // Rides on the playhead, kept inside the strip at the ends.
                    .position(x: min(max(position, 44), max(44, width - 44)), y: proxy.size.height / 2)
            }
            .modifier(ScrubGesture(width: width))
        }
        .frame(height: Self.height)
        // Assistive technologies get a standard slider over the same range and step.
        .accessibilityRepresentation {
            Slider(
                value: Binding(get: { Double(model.offsetMinutes) }, set: { model.offsetMinutes = Int($0.rounded()) }),
                in: Double(-TimelineScale.rangeMinutes)...Double(TimelineScale.rangeMinutes),
                step: Double(TimelineScale.step)
            ) {
                Text("Time")
            }
            .accessibilityValue(Text(model.isPreviewing
                ? TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(TimeInterval(model.offsetMinutes) * 60))
                : String(localized: "Now")))
        }
    }

    /// "−12h" / "+12h" at either end of the range.
    private func edgeLabel(_ date: Date) -> some View {
        Text(TimeMath.deltaLabel(from: now, to: date))
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }
}
