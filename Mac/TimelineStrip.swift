import SwiftUI

/// Geometry shared by every timeline in the window: 24 hours, centered on now unless a preview
/// more than 12 hours away moves them to the day after or before (see `WindowModel.shift(at:)`).
enum TimelineScale {
    /// Same range and step as the slider in the iOS app: 12 hours either side, 15 minutes.
    static let rangeMinutes = 12 * 60
    static let step = 15
    static let span = TimeInterval(2 * rangeMinutes * 60)
    /// The hours Best Meeting Time counts as working time (`MeetingFinder.score`).
    static let workHours = 9..<18

    /// Where the timelines start: 12 hours before now, moved by `shift` minutes.
    static func start(now: Date, shift: Int) -> Date {
        now.addingTimeInterval(TimeInterval(shift) * 60 - span / 2)
    }

    /// Position of `date` along a timeline, 0 at its start and 1 at its end.
    static func fraction(of date: Date, now: Date, shift: Int) -> Double {
        date.timeIntervalSince(start(now: now, shift: shift)) / span
    }

    /// The moment at a position along a timeline, snapped to the nearest step from now.
    static func moment(atFraction fraction: Double, now: Date, shift: Int) -> Date {
        let minutes = Double(shift) + (min(1, max(0, fraction)) - 0.5) * Double(2 * rangeMinutes)
        let snapped = Int((minutes / Double(step)).rounded()) * step
        return TimeMath.topOfMinute(now).addingTimeInterval(TimeInterval(snapped) * 60)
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

/// Where the pointer rests over a timeline. Apart from `WindowModel` so that moving the pointer
/// redraws the timelines and nothing else.
@MainActor
final class TimelineHover: ObservableObject {
    @Published var fraction: Double?
}

/// Dragging or clicking anywhere on a timeline moves the previewed time there; resting the
/// pointer on one shows that moment in every timeline.
private struct ScrubGesture: ViewModifier {
    @EnvironmentObject private var model: WindowModel
    @EnvironmentObject private var hover: TimelineHover
    @Environment(\.layoutDirection) private var direction
    let width: CGFloat

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            // High priority: inside a list row a plain drag would start reordering the row.
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if hover.fraction != nil { hover.fraction = nil }
                        model.scrub(toFraction: TimelineScale.fraction(atX: value.location.x, width: width, direction: direction))
                    }
            )
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    hover.fraction = TimelineScale.fraction(atX: location.x, width: width, direction: direction)
                case .ended:
                    hover.fraction = nil
                }
            }
    }
}

/// One city's day, labeled in that city's own hours and shaded by night, day and working hours.
/// Every strip in the window shares the same time axis, so the playheads line up down the list.
struct TimelineStrip: View {
    let now: Date
    let timeZone: TimeZone
    let target: Date?
    /// See `WindowModel.shift(at:)`.
    let shift: Int

    @EnvironmentObject private var hover: TimelineHover
    /// Observed so that a change of accent or time format redraws the strip at once.
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var colorScheme

    /// About as tall as the two lines of name beside it: a Mac window has the room.
    static let height: CGFloat = 46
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
        let start = TimelineScale.start(now: now, shift: shift)
        let end = start.addingTimeInterval(TimelineScale.span)
        let bar = CGRect(x: 0, y: Self.barInset, width: size.width, height: size.height - 2 * Self.barInset)
        func x(_ date: Date) -> CGFloat {
            TimelineScale.x(TimelineScale.fraction(of: date, now: now, shift: shift), width: size.width, direction: direction)
        }

        // Hours: night, day (the rule of the sun and moon symbols) and working hours.
        var cells = context
        cells.clip(to: Path(roundedRect: bar, cornerRadius: 9, style: .continuous))
        cells.fill(Path(bar), with: .color(Color(nsColor: .controlBackgroundColor)))
        var hours: [Date] = []
        var hour = TimeMath.topOfHour(start, in: timeZone)
        while hour < end {
            hours.append(hour)
            let next = hour.addingTimeInterval(3600)
            let x0 = x(max(hour, start)), x1 = x(min(next, end))
            let cell = CGRect(x: min(x0, x1), y: bar.minY, width: abs(x1 - x0), height: bar.height)
            cells.fill(Path(cell), with: .color(fill(for: hour)))
            hour = next
        }

        let nowX = x(now)
        let head = target.map(x)
        let hoverMoment = hover.fraction.map { TimelineScale.moment(atFraction: $0, now: now, shift: shift) }
        let hoverX = hoverMoment.map(x)

        // Hour labels sit on their tick; fewer of them as the strip narrows.
        let hourWidth = size.width / 24
        let stride = hourWidth >= 28 ? 1 : (hourWidth >= 16 ? 2 : (hourWidth >= 10 ? 3 : 6))
        for tick in hours where tick > start {
            let localHour = TimeMath.hour(tick, timeZone)
            let position = x(tick)
            if localHour == 0 {
                // Midnight: the date changes here.
                let line = CGRect(x: position - 0.5, y: bar.minY, width: 1, height: bar.height)
                cells.fill(Path(line), with: .color(.primary.opacity(0.35)))
            }
            guard localHour % stride == 0, position > 10, position < size.width - 10 else { continue }
            // A label under the now line, the playhead or the hover readout would be struck through.
            guard abs(position - nowX) > 10, head.map({ abs(position - $0) > 10 }) ?? true,
                  hoverX.map({ abs(position - $0) > 34 }) ?? true else { continue }
            let label = Text(TimeMath.hourTick(tick, timeZone))
                .font(.system(size: 12, weight: localHour == 0 ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(localHour == 0 ? Color.primary : Color.secondary)
            // Next to the midnight line rather than on it.
            let anchor: UnitPoint = localHour == 0 ? (direction == .rightToLeft ? .trailing : .leading) : .center
            let nudge: CGFloat = localHour == 0 ? (direction == .rightToLeft ? -3 : 3) : 0
            cells.draw(cells.resolve(label), at: CGPoint(x: position + nudge, y: bar.midY), anchor: anchor)
        }

        // Now, when this day holds it, and the previewed moment.
        if nowX >= 0, nowX <= size.width {
            let nowLine = CGRect(x: nowX - 0.75, y: bar.minY, width: 1.5, height: bar.height)
            context.fill(Path(nowLine), with: .color(.primary.opacity(head == nil ? 0.85 : 0.3)))
        }
        if let head {
            let playhead = CGRect(x: head - 1.5, y: 0, width: 3, height: size.height)
            context.fill(Path(roundedRect: playhead, cornerRadius: 1.5), with: .color(settings.accent.color))
        }

        // The moment under the pointer, read on this city's clock.
        if let hoverMoment, let hoverX {
            let line = CGRect(x: hoverX - 0.5, y: bar.minY, width: 1, height: bar.height)
            context.fill(Path(line), with: .color(.primary.opacity(0.6)))
            let text = context.resolve(
                Text(TimeMath.shortTime(hoverMoment, timeZone))
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.primary)
            )
            let textSize = text.measure(in: size)
            let pill = CGSize(width: textSize.width + 12, height: textSize.height + 4)
            let midX = min(max(hoverX, pill.width / 2), size.width - pill.width / 2)
            let rect = CGRect(x: midX - pill.width / 2, y: bar.midY - pill.height / 2, width: pill.width, height: pill.height)
            context.fill(Path(roundedRect: rect, cornerRadius: pill.height / 2), with: .color(Color(nsColor: .windowBackgroundColor)))
            context.stroke(Path(roundedRect: rect, cornerRadius: pill.height / 2), with: .color(.primary.opacity(0.25)), lineWidth: 0.5)
            context.draw(text, at: CGPoint(x: midX, y: bar.midY), anchor: .center)
        }
    }

    private func fill(for hour: Date) -> Color {
        let dark = colorScheme == .dark
        if TimelineScale.workHours.contains(TimeMath.hour(hour, timeZone)) {
            return Color.orange.opacity(dark ? 0.40 : 0.32)
        }
        if TimeMath.isDaytime(hour, timeZone) {
            return Color.orange.opacity(dark ? 0.18 : 0.12)
        }
        return Color.indigo.opacity(dark ? 0.30 : 0.14)
    }
}

/// The scale above the timelines: their two ends and the previewed offset riding on the playhead.
/// It is also the adjustable element that stands in for all the strips below it.
struct TimelineScaleHeader: View {
    let now: Date
    @EnvironmentObject private var model: WindowModel
    @EnvironmentObject private var settings: SettingsStore

    static let height: CGFloat = 22

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let offset = model.offsetMinutes(at: now)
            let shift = model.shift(at: now)
            let start = TimelineScale.start(now: now, shift: shift)
            // From the leading edge, which is what `position` counts from in either direction.
            let position = CGFloat(TimelineScale.fraction(of: now.addingTimeInterval(TimeInterval(offset) * 60), now: now, shift: shift)) * width
            ZStack {
                HStack {
                    edgeLabel(start)
                    Spacer()
                    edgeLabel(start.addingTimeInterval(TimelineScale.span))
                }
                // Hidden while the readout is close enough to cover them.
                .opacity(abs(offset - shift) > TimelineScale.rangeMinutes * 3 / 4 ? 0 : 1)
                Text(model.isPreviewing ? TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(TimeInterval(offset) * 60)) : String(localized: "Now"))
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(model.isPreviewing ? settings.accent.color : Color.primary)
                    .lineLimit(1)
                    .fixedSize()
                    // Rides on the playhead, kept inside the strip at the ends.
                    .position(x: min(max(position, 44), max(44, width - 44)), y: proxy.size.height / 2)
            }
            .modifier(ScrubGesture(width: width))
        }
        .frame(height: Self.height)
        // Assistive technologies get a standard slider over the same reach and step.
        .accessibilityRepresentation {
            Slider(
                value: Binding(get: { Double(model.offsetMinutes(at: now)) }, set: { model.setOffset(Int($0.rounded())) }),
                in: Double(-WindowModel.reachMinutes)...Double(WindowModel.reachMinutes),
                step: Double(TimelineScale.step)
            ) {
                Text("Time")
            }
            .accessibilityValue(Text(model.isPreviewing
                ? TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(TimeInterval(model.offsetMinutes(at: now)) * 60))
                : String(localized: "Now")))
        }
    }

    /// "−12h" / "+12h", or "Now" / "+24h" for the day after now.
    private func edgeLabel(_ date: Date) -> some View {
        Text(TimeMath.deltaLabel(from: now, to: date))
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }
}

/// "09:00–18:00" beside a swatch of the working-hours shade: the key to the timelines' colors.
struct WorkHoursKey: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.orange.opacity(colorScheme == .dark ? 0.40 : 0.32))
                .frame(width: 14, height: 10)
            Text(verbatim: "\(time(TimelineScale.workHours.lowerBound))–\(time(TimelineScale.workHours.upperBound))")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        // Settings is observed for the time format; the text reads it through TimeMath.
        .id(settings.hourCycle)
    }

    private func time(_ hour: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return TimeMath.shortTime(date, .current)
    }
}
