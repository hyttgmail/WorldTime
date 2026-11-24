import SwiftUI
import UIKit

/// Draggable time ruler: ±12 hours around now, snapping to 15 minutes, haptic tick per hour.
struct ScrubberPanel: View {
    let now: Date
    @Binding var offsetMinutes: Int

    static let rangeMinutes = 12 * 60
    static let step = 15

    @State private var lastHour: Int?
    private let haptics = UISelectionFeedbackGenerator()

    var body: some View {
        let target = now.addingTimeInterval(TimeInterval(offsetMinutes) * 60)
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(offsetMinutes == 0 ? String(localized: "Now") : TimeMath.deltaLabel(from: now, to: target))
                        .font(.headline)
                        .foregroundStyle(offsetMinutes == 0 ? Color.primary : Palette.accent)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(offsetMinutes == 0 ? String(localized: "Drag to compare times") : localSummary(target))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if offsetMinutes != 0 {
                    Button("Now") {
                        withAnimation(.snappy) { offsetMinutes = 0 }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            Ruler(now: now, offsetMinutes: offsetMinutes, onDrag: scrub(toFraction:), onEnd: { lastHour = nil })
                .frame(height: 44)
                .accessibilityElement()
                .accessibilityLabel(Text("Time"))
                .accessibilityIdentifier("scrubber")
                .accessibilityValue(Text(TimeMath.deltaLabel(from: now, to: target)))
                .accessibilityAdjustableAction { direction in
                    let delta = direction == .increment ? 60 : -60
                    offsetMinutes = clamp(offsetMinutes + delta)
                }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial)
    }

    /// "Local Time 9:30 PM · Tomorrow"
    private func localSummary(_ target: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: target)).day ?? 0
        return "\(CityCatalog.local.name) \(TimeMath.shortTime(target, .current)) · \(TimeMath.dayLabel(days))"
    }

    private func scrub(toFraction fraction: CGFloat) {
        let f = min(max(fraction, 0), 1)
        let raw = (Double(f) * 2 - 1) * Double(Self.rangeMinutes)
        let snapped = clamp(Int((raw / Double(Self.step)).rounded()) * Self.step)
        guard snapped != offsetMinutes else { return }
        offsetMinutes = snapped
        let hour = Int((Double(snapped) / 60).rounded(.down))
        if hour != lastHour {
            haptics.selectionChanged()
            lastHour = hour
        }
    }

    private func clamp(_ minutes: Int) -> Int {
        min(max(minutes, -Self.rangeMinutes), Self.rangeMinutes)
    }
}

private struct Ruler: View {
    let now: Date
    let offsetMinutes: Int
    let onDrag: (CGFloat) -> Void
    let onEnd: () -> Void

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let range = Double(ScrubberPanel.rangeMinutes)
            let x = { (minutes: Double) -> CGFloat in CGFloat((minutes / range + 1) / 2) * width }
            // Minutes from now to each whole local hour in range.
            let firstHour = TimeMath.topOfHour(now).addingTimeInterval(-range * 60)
            let hours: [Date] = (0...25).map { firstHour.addingTimeInterval(TimeInterval($0) * 3600) }
                .filter { abs($0.timeIntervalSince(now)) <= range * 60 }
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(height: 4)
                    .offset(y: 26)
                // Filled span between now and the selection.
                let a = x(0), b = x(Double(offsetMinutes))
                Capsule()
                    .fill(Palette.accent)
                    .frame(width: abs(b - a), height: 4)
                    .offset(x: min(a, b), y: 26)
                ForEach(hours, id: \.self) { hour in
                    let minutes = hour.timeIntervalSince(now) / 60
                    let isMajor = TimeMath.hour(hour, .current) % 3 == 0
                    VStack(spacing: 2) {
                        Text(isMajor ? TimeMath.hourTick(hour) : " ")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 24)
                        Rectangle()
                            .fill(Color.secondary.opacity(isMajor ? 0.7 : 0.35))
                            .frame(width: 1, height: isMajor ? 10 : 6)
                    }
                    .offset(x: x(minutes) - 12, y: 6)
                }
                // Live marker.
                Rectangle()
                    .fill(Color.primary.opacity(0.5))
                    .frame(width: 2, height: 14)
                    .offset(x: x(0) - 1, y: 21)
                // Knob.
                Circle()
                    .fill(Palette.accent)
                    .overlay(Circle().stroke(Color(uiColor: .systemBackground), lineWidth: 3))
                    .frame(width: 22, height: 22)
                    .shadow(radius: 2, y: 1)
                    .offset(x: b - 11, y: 17)
            }
            .frame(width: width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { onDrag($0.location.x / max(width, 1)) }
                    .onEnded { _ in onEnd() }
            )
        }
    }
}
