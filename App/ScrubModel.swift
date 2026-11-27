import SwiftUI

/// The moment being previewed in the app. It is the same preview the Home Screen widgets show:
/// an absolute moment, kept in the shared defaults, that expires 15 minutes after its last change.
/// Keeping a moment rather than an offset from now is what lets the app and the widgets agree.
@MainActor
final class ScrubModel: ObservableObject {
    /// Furthest the preview reaches from now, with the step buttons; the slider covers half of it.
    static let rangeMinutes = 24 * 60

    @Published private var scrub: SharedStore.Scrub?
    /// Whole hours of the last offset the user chose: the trigger for one haptic tick per hour.
    /// Not derived from the offset, which shrinks by itself as the minutes pass.
    @Published private(set) var hapticHour = 0
    /// A short message shown in the scrubber for a moment, such as what a jump was for.
    @Published private(set) var notice: String?

    private var commitTask: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var isDemo = false

    init() {
        #if DEBUG
        // Screenshot hook: -demoScrubMinutes 195 (a negative value is parsed as a flag).
        let minutes = UserDefaults.standard.integer(forKey: "demoScrubMinutes")
        if minutes != 0 {
            let now = Date()
            scrub = SharedStore.Scrub(
                target: TimeMath.topOfMinute(now).addingTimeInterval(TimeInterval(minutes) * 60),
                expires: now.addingTimeInterval(SharedStore.scrubLifetime)
            )
            isDemo = true
        }
        #endif
    }

    /// The previewed moment, or nil for live time, which is also what an expired preview gives.
    func target(at now: Date) -> Date? {
        guard let scrub, scrub.expires > now else { return nil }
        return scrub.target
    }

    func offsetMinutes(at now: Date) -> Int {
        guard let target = target(at: now) else { return 0 }
        return Int((target.timeIntervalSince(now) / 60).rounded())
    }

    /// Moves the preview to `minutes` from now; 0 returns to live time.
    func setOffset(_ minutes: Int, now: Date) {
        let clamped = max(-Self.rangeMinutes, min(Self.rangeMinutes, minutes))
        if clamped == 0 {
            scrub = nil
        } else {
            scrub = SharedStore.Scrub(
                target: TimeMath.topOfMinute(now).addingTimeInterval(TimeInterval(clamped) * 60),
                expires: now.addingTimeInterval(SharedStore.scrubLifetime)
            )
        }
        hapticHour = Int((Double(clamped) / 60).rounded(.down))
        scheduleCommit()
    }

    /// Moves the preview to an exact moment, held within a day of now.
    func setTarget(_ target: Date, now: Date) {
        let range = TimeInterval(Self.rangeMinutes) * 60
        let held = min(max(target, now.addingTimeInterval(-range)), now.addingTimeInterval(range))
        scrub = SharedStore.Scrub(target: held, expires: now.addingTimeInterval(SharedStore.scrubLifetime))
        hapticHour = Int((held.timeIntervalSince(now) / 3600).rounded(.down))
        scheduleCommit()
    }

    func shift(byMinutes delta: Int, now: Date) {
        setOffset(offsetMinutes(at: now) + delta, now: now)
    }

    func reset() {
        scrub = nil
        hapticHour = 0
        scheduleCommit()
    }

    func announce(_ text: String) {
        notice = text
        AccessibilityNotification.Announcement(text).post()
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    /// On returning to the app: take over the preview a widget left, or drop ours if it is gone.
    func adoptShared(now: Date = .now) {
        guard !isDemo else { return }
        commitTask?.cancel()
        scrub = SharedStore.scrub(at: now)
    }

    /// On leaving the app: write a change that is still waiting out its pause.
    func flush() {
        guard commitTask != nil else { return }
        commitTask?.cancel()
        commit()
    }

    /// Writes once the user pauses, not on every step of a drag: each write reloads the widgets.
    private func scheduleCommit() {
        commitTask?.cancel()
        commitTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            self?.commit()
        }
    }

    private func commit() {
        commitTask = nil
        guard !isDemo else { return }
        SharedStore.setScrub(target: scrub?.target)
        SharedStore.reloadWidgets()
    }
}
