import AppKit
import SwiftUI

/// Turns two-finger horizontal swipes (and Shift with a mouse wheel) over its area into steps
/// along the timelines. Vertical scrolling passes through, so a list underneath still scrolls.
/// An event monitor rather than an overlaid view: a view on top would take the clicks and drags
/// of the timelines as well.
struct HorizontalScroll: NSViewRepresentable {
    /// Whole steps: positive is later, toward the trailing end of the timelines.
    let onSteps: (Int) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }

    func updateNSView(_ view: Catcher, context: Context) {
        view.onSteps = onSteps
        view.isRightToLeft = context.environment.layoutDirection == .rightToLeft
    }

    final class Catcher: NSView {
        var onSteps: ((Int) -> Void)?
        var isRightToLeft = false
        private var monitor: Any?
        /// Swipe distance not yet turned into a step.
        private var pending: CGFloat = 0
        /// Decided at the start of each swipe and kept to its end, momentum included, so a swipe
        /// that drifts diagonally neither scrolls the list nor jumps between the two.
        private var isHorizontal: Bool?

        /// Points of trackpad travel per 15-minute step.
        private static let pointsPerStep: CGFloat = 14

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handle(event) ?? event
            }
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard let window, event.window === window,
                  bounds.contains(convert(event.locationInWindow, from: nil)) else { return event }
            // The glide after a swipe: kept off the list after a sideways swipe, otherwise ignored
            // here so a stop is where the fingers stopped.
            if !event.momentumPhase.isEmpty { return isHorizontal == true ? nil : event }
            let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
            // A mouse wheel has no phases: every notch is a gesture of its own.
            if event.phase.isEmpty || event.phase.contains(.began) || event.phase.contains(.mayBegin) {
                isHorizontal = nil
                pending = 0
            }
            if isHorizontal == nil {
                guard abs(dx) > 0.5 || abs(dy) > 0.5 else { return event }
                isHorizontal = abs(dx) > abs(dy)
            }
            guard isHorizontal == true else { return event }
            // The way the fingers move, whatever the scroll direction setting: toward the trailing
            // end is later, as when dragging the playhead.
            let fingers = event.isDirectionInvertedFromDevice ? dx : -dx
            pending += event.hasPreciseScrollingDeltas ? fingers : fingers * Self.pointsPerStep
            let steps = Int(pending / Self.pointsPerStep)
            if steps != 0 {
                pending -= CGFloat(steps) * Self.pointsPerStep
                onSteps?(isRightToLeft ? -steps : steps)
            }
            return nil
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
