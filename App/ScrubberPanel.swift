import SwiftUI

/// Floating glass panel that previews another moment: a system slider for ±12 hours around now in
/// 15-minute steps, and step buttons that reach a full day either way.
/// The slider's fill grows from "now" (the neutral value) in either direction.
struct ScrubberPanel: View {
    let now: Date
    @EnvironmentObject private var scrub: ScrubModel
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var store: CityStore

    static let sliderMinutes = 12 * 60
    static let step = 15
    /// Step buttons, in minutes. Laid out leading to trailing, so they mirror with the slider.
    static let steps = [-180, -60, 60, 180]

    var body: some View {
        let offset = scrub.offsetMinutes(at: now)
        let target = scrub.target(at: now)
        let isPreviewing = target != nil
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(target.map { TimeMath.deltaLabel(from: now, to: $0) } ?? String(localized: "Now"))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(isPreviewing ? settings.accent.color : .primary)
                        .contentTransition(.numericText())
                    Text(scrub.notice ?? target.map(anchorSummary) ?? String(localized: "Drag to compare times"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        // One line in every language: a second one would make the panel jump.
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer()
                if isPreviewing {
                    Button {
                        withAnimation(.snappy) { scrub.reset() }
                    } label: {
                        // An action, not the state: "Now" alone also titles the panel in live time.
                        // Some languages say it at length; then the short word.
                        ViewThatFits(in: .horizontal) {
                            Text("Back to Now")
                            Text("Now")
                        }
                    }
                    .accessibilityLabel(Text("Back to Now"))
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .transition(.opacity.combined(with: .scale))
                }
            }
            slider(offset: offset)
            stepButtons(offset: offset)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .glassPanel(cornerRadius: 30)
        // On wide windows (iPad, the unfolded iPhone Duo) keep the panel at a comfortable
        // width, centered, instead of stretching edge to edge. No effect on iPhone widths.
        .frame(maxWidth: 560)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .animation(.snappy, value: isPreviewing)
        .animation(.snappy, value: scrub.notice)
        // One tick of haptic feedback per hour crossed.
        .sensoryFeedback(.selection, trigger: scrub.hapticHour)
    }

    /// The slider shows the offset held to its own range: past ±12 hours, reached with the step
    /// buttons, the thumb rests at the end.
    private func value(offset: Int) -> Binding<Double> {
        Binding(
            get: { Double(max(-Self.sliderMinutes, min(Self.sliderMinutes, offset))) },
            set: { scrub.setOffset(Int(($0 / Double(Self.step)).rounded()) * Self.step, now: now) }
        )
    }

    private var range: ClosedRange<Double> { Double(-Self.sliderMinutes)...Double(Self.sliderMinutes) }

    private static let tickValues: [Double] = stride(from: -sliderMinutes, through: sliderMinutes, by: 180).map(Double.init)

    @ViewBuilder private func slider(offset: Int) -> some View {
        let start = now.addingTimeInterval(TimeInterval(-Self.sliderMinutes) * 60)
        let end = now.addingTimeInterval(TimeInterval(Self.sliderMinutes) * 60)
        Group {
            if #available(iOS 26.0, *) {
                // No `step:` here: a stepped slider draws a tick per step (97 of them).
                // The binding already snaps to 15 minutes; ticks mark every 3 hours.
                Slider(
                    value: value(offset: offset),
                    in: range,
                    neutralValue: 0,
                    label: { Text("Time") },
                    minimumValueLabel: { edgeLabel(start) },
                    maximumValueLabel: { edgeLabel(end) },
                    ticks: {
                        SliderTickContentForEach(Self.tickValues, id: \.self) { v in SliderTick(v) }
                    }
                )
            } else {
                Slider(value: value(offset: offset), in: range, step: Double(Self.step)) {
                    Text("Time")
                } minimumValueLabel: {
                    edgeLabel(start)
                } maximumValueLabel: {
                    edgeLabel(end)
                }
                // Without a neutral value the fill starts at -12h; keep it neutral so it
                // doesn't read as progress.
                .tint(Color(uiColor: .systemGray3))
            }
        }
        .accessibilityIdentifier("scrubber")
        .accessibilityValue(Text(offset == 0
            ? String(localized: "Now")
            : TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(TimeInterval(offset) * 60))))
        .accessibilityAdjustableAction { direction in
            // One hour per swipe, as with the previous ruler.
            let delta = direction == .increment ? 60 : (direction == .decrement ? -60 : 0)
            scrub.shift(byMinutes: delta, now: now)
        }
    }

    /// "−3h  −1h  +1h  +3h": whole-hour steps, which also carry the preview past the slider's
    /// ends, up to a day from now.
    private func stepButtons(offset: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(Self.steps, id: \.self) { minutes in
                let stepEnd = now.addingTimeInterval(TimeInterval(minutes) * 60)
                Button {
                    withAnimation(.snappy) { scrub.shift(byMinutes: minutes, now: now) }
                } label: {
                    Text(TimeMath.deltaLabel(from: now, to: stepEnd))
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .disabled(minutes < 0 ? offset <= -ScrubModel.rangeMinutes : offset >= ScrubModel.rangeMinutes)
                .accessibilityIdentifier("step\(minutes)")
                .accessibilityLabel(Text(minutes < 0 ? "Earlier" : "Later"))
                .accessibilityValue(Text(Duration.seconds(abs(minutes) * 60).formatted(.units(allowed: [.hours], width: .wide))))
            }
        }
    }

    /// "−12h" / "+12h" at either end of the slider.
    private func edgeLabel(_ date: Date) -> some View {
        Text(TimeMath.deltaLabel(from: now, to: date))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }

    /// "Local Time 01:20 · Tomorrow", or the same for the anchor city: "Tokyo 17:20 · Tomorrow".
    /// The day is counted from today here, as in the list.
    private func anchorSummary(_ target: Date) -> String {
        let city = store.anchor ?? CityCatalog.local
        let days = TimeMath.dayOffset(target, city.timeZone, today: now)
        return "\(city.name) \(TimeMath.shortTime(target, city.timeZone)) · \(TimeMath.dayLabel(days))"
    }
}

extension View {
    /// Keeps full-width bar content off the fold of a partly folded iPhone Duo: when the fold runs
    /// vertically through the bar (the inner display held sideways, like a book), the content moves
    /// to the wider side of it. No effect when there is no fold region.
    func avoidingFold() -> some View {
        modifier(FoldAvoidance())
    }
}

private struct FoldAvoidance: ViewModifier {
    /// Horizontal insets that put the content beside the fold; zero when there is none.
    @State private var insets = EdgeInsets()

    func body(content: Content) -> some View {
        content
            .padding(.leading, insets.leading)
            .padding(.trailing, insets.trailing)
            // Measure the full bar width, which does not change with the insets above.
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: EdgeInsets.self) { proxy in
                Self.insets(in: proxy)
            } action: { newValue in
                withAnimation(.snappy) { insets = newValue }
            }
    }

    private static func insets(in proxy: GeometryProxy) -> EdgeInsets {
        guard #available(iOS 27.1, *) else { return EdgeInsets() }
        let bounds = CGRect(origin: .zero, size: proxy.size)
        // A division region exists only while the device is partly folded, and its frame already
        // includes the margins interactive content should keep from the crease.
        let fold = proxy.reservedRegions(kind: .division)
            .map(\.frame)
            .first { $0.height > $0.width && $0.intersects(bounds) }
        guard let fold else { return EdgeInsets() }
        let leadingRoom = fold.minX
        let trailingRoom = bounds.width - fold.maxX
        // Prefer the wider side; on a tie take the leading side, where system sheets go too.
        return leadingRoom >= trailingRoom
            ? EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: max(0, bounds.width - fold.minX))
            : EdgeInsets(top: 0, leading: max(0, fold.maxX), bottom: 0, trailing: 0)
    }
}
