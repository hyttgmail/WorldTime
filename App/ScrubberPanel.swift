import SwiftUI

/// Floating glass panel with a system slider: ±12 hours around now in 15-minute steps.
/// The fill grows from "now" (the neutral value) in either direction.
struct ScrubberPanel: View {
    let now: Date
    @Binding var offsetMinutes: Int

    static let rangeMinutes = 12 * 60
    static let step = 15

    var body: some View {
        let target = now.addingTimeInterval(TimeInterval(offsetMinutes) * 60)
        let isPreviewing = offsetMinutes != 0
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(isPreviewing ? TimeMath.deltaLabel(from: now, to: target) : String(localized: "Now"))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(isPreviewing ? Palette.accent : .primary)
                        .contentTransition(.numericText())
                    Text(isPreviewing ? localSummary(target) : String(localized: "Drag to compare times"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                if isPreviewing {
                    Button("Now") {
                        withAnimation(.snappy) { offsetMinutes = 0 }
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .transition(.opacity.combined(with: .scale))
                }
            }
            slider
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
        // One tick of haptic feedback per hour crossed.
        .sensoryFeedback(.selection, trigger: Int((Double(offsetMinutes) / 60).rounded(.down)))
    }

    private var value: Binding<Double> {
        Binding(
            get: { Double(offsetMinutes) },
            set: { offsetMinutes = Int(($0 / Double(Self.step)).rounded()) * Self.step }
        )
    }

    private var range: ClosedRange<Double> { Double(-Self.rangeMinutes)...Double(Self.rangeMinutes) }

    private static let tickValues: [Double] = stride(from: -rangeMinutes, through: rangeMinutes, by: 180).map(Double.init)

    @ViewBuilder private var slider: some View {
        let start = now.addingTimeInterval(TimeInterval(-Self.rangeMinutes) * 60)
        let end = now.addingTimeInterval(TimeInterval(Self.rangeMinutes) * 60)
        Group {
            if #available(iOS 26.0, *) {
                // No `step:` here: a stepped slider draws a tick per step (97 of them).
                // The binding already snaps to 15 minutes; ticks mark every 3 hours.
                Slider(
                    value: value,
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
                Slider(value: value, in: range, step: Double(Self.step)) {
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
        .accessibilityValue(Text(offsetMinutes == 0
            ? String(localized: "Now")
            : TimeMath.deltaLabel(from: now, to: now.addingTimeInterval(TimeInterval(offsetMinutes) * 60))))
        .accessibilityAdjustableAction { direction in
            // One hour per swipe, as with the previous ruler.
            let delta = direction == .increment ? 60 : (direction == .decrement ? -60 : 0)
            offsetMinutes = max(-Self.rangeMinutes, min(Self.rangeMinutes, offsetMinutes + delta))
        }
    }

    /// "−12h" / "+12h" at either end of the range.
    private func edgeLabel(_ date: Date) -> some View {
        Text(TimeMath.deltaLabel(from: now, to: date))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
    }

    /// "Local Time 01:20 · Tomorrow"
    private func localSummary(_ target: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: target)).day ?? 0
        return "\(CityCatalog.local.name) \(TimeMath.shortTime(target, .current)) · \(TimeMath.dayLabel(days))"
    }
}
