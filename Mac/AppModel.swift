import AppKit
import Combine
import SwiftUI

/// The app's long-lived state, shared by the window, the menu bar item and the Dock menu.
@MainActor
final class AppModel {
    static let shared = AppModel()

    let store = CityStore()
    let clock: MinuteClock
    let window: WindowModel
    let settings = SettingsStore()
    let flight = FlightStore()
    let loginItem = LoginItem()
    let hover = TimelineHover()

    private var appearanceObserver: AnyCancellable?

    private init() {
        let clock = MinuteClock()
        self.clock = clock
        window = WindowModel(clock: clock)
        appearanceObserver = settings.$appearance.sink { appearance in
            #if DEBUG
            // Screenshot hook: -demoDark YES
            if UserDefaults.standard.bool(forKey: "demoDark") {
                NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
                return
            }
            #endif
            NSApplication.shared.appearance = appearance.appAppearance
        }
    }

    /// Opens (or brings forward) the main window. Set by SwiftUI views, which own the open-window
    /// action; used by the Dock menu, which is plain AppKit.
    var openMainWindow: (() -> Void)?

    /// Brings the app and its window forward, selecting a city when one is given.
    func showMainWindow(selecting city: City? = nil) {
        if let city { window.selection = [city.id] }
        openMainWindow?()
        // Called from the menu bar item or the Dock menu, when another app is usually in front.
        // A plain `activate()` only asks for activation, and the window opens behind that app.
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// The previewed moment and what the main window is showing. The menu bar panel previews the
/// same moment as the window.
@MainActor
final class WindowModel: ObservableObject {
    /// Furthest a preview reaches from now, as on iPhone; the timelines show half of it at a time.
    static let reachMinutes = 24 * 60

    /// The previewed moment; nil is live time. A moment rather than an offset from now, as on
    /// iPhone: a jump to a meeting hour or a landing time stays on that time as the minutes pass.
    @Published private(set) var target: Date?
    /// Which 24 hours the timelines show, in minutes from now: 0 is 12 hours either side of now,
    /// ±720 the day after or before now, for a preview more than 12 hours away. Steps and jumps
    /// move it; a drag stays inside the day it starts in.
    @Published private(set) var windowShift = 0
    @Published var selection: Set<City.ID> = WindowModel.initialSelection
    @Published var showingPicker = WindowModel.initialShowPicker
    @Published var showingFlight = WindowModel.initialShowFlight
    /// The pointer over a timeline, as a fraction of it; nil while it is elsewhere.
    @Published var hoverFraction: Double?
    /// What a jump was for, shown under the window title for a moment.
    @Published private(set) var notice: String?

    private let clock: MinuteClock
    private var noticeTask: Task<Void, Never>?

    init(clock: MinuteClock) {
        self.clock = clock
        #if DEBUG
        // Screenshot hook: -demoScrubMinutes 195 (a negative value is parsed as a flag).
        let minutes = UserDefaults.standard.integer(forKey: "demoScrubMinutes")
        if minutes != 0 { set(TimeMath.topOfMinute(clock.now).addingTimeInterval(TimeInterval(minutes) * 60)) }
        #endif
    }

    var isPreviewing: Bool { target != nil }

    /// Whole minutes from the current minute to the previewed moment; 0 for live time. Counted
    /// from the top of the minute, as previews are set: `now` is whenever the clock last ticked.
    func offsetMinutes(at now: Date) -> Int {
        guard let target else { return 0 }
        return Int((target.timeIntervalSince(TimeMath.topOfMinute(now)) / 60).rounded())
    }

    /// The 24 hours the timelines show for the preview at `now`: the stored day while the preview
    /// is inside it, otherwise the one that holds it, preferring the day around now.
    func shift(at now: Date) -> Int {
        let offset = offsetMinutes(at: now)
        let half = TimelineScale.rangeMinutes
        if abs(offset - windowShift) <= half { return windowShift }
        return offset > half ? half : (offset < -half ? -half : 0)
    }

    func shift(by minutes: Int) {
        let now = clock.now
        set((target ?? TimeMath.topOfMinute(now)).addingTimeInterval(TimeInterval(minutes) * 60))
    }

    func reset() { set(nil) }

    /// Moves the preview to `minutes` from now, as the accessible slider does.
    func setOffset(_ minutes: Int) {
        set(TimeMath.topOfMinute(clock.now).addingTimeInterval(TimeInterval(minutes) * 60))
    }

    /// Moves the preview to a position along the timelines (0 at their start, 1 at their end).
    func scrub(toFraction fraction: Double) {
        let now = clock.now
        set(TimelineScale.moment(atFraction: fraction, now: now, shift: shift(at: now)))
    }

    /// Moves the preview to an exact moment, such as a landing time.
    func preview(_ moment: Date, notice: String? = nil) {
        set(moment)
        if let notice { announce(notice) }
    }

    /// Jumps the preview to the hour, within the coming day, at which `cities` overlap best in
    /// working and waking hours, as Best Meeting Time does on iPhone.
    func previewBestMeetingTime(for cities: [City]) {
        let now = clock.now
        let best = MeetingFinder.bestHour(for: cities, now: now)
        // The current hour is the best: that is now, not a preview of a few minutes ago.
        set(best <= now ? nil : best)
        announce(String(localized: "Best overlap of working hours"))
    }

    /// Puts the times of `cities` on the pasteboard, one city a line: at `date`, or at the
    /// previewed moment when none is given.
    func copyTimes(of cities: [City], at date: Date? = nil) {
        guard !cities.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.timesText(cities, at: date ?? target ?? clock.now), forType: .string)
    }

    /// "Tokyo  Thu, Nov 27  14:00"; Local Time goes by its zone's name, which means something to
    /// whoever the text is sent to.
    static func timesText(_ cities: [City], at date: Date) -> String {
        cities.map { city in
            let tz = city.timeZone
            var name = city.name
            if city.isLocal {
                let zone = TimeMath.zoneName(tz, at: date)
                name = zone.prefix(1).uppercased(with: .current) + zone.dropFirst()
            }
            return "\(name)  \(TimeMath.shortDate(date, tz))  \(TimeMath.shortTime(date, tz))"
        }
        .joined(separator: "\n")
    }

    /// Every change of the preview goes through here: held within a day of now, the current minute
    /// is live time, and the timelines follow a preview that leaves the day they show.
    private func set(_ moment: Date?) {
        let now = clock.now
        let oldHour = offsetMinutes(at: now).floorHours
        guard let moment else {
            target = nil
            windowShift = 0
            return
        }
        let reach = TimeInterval(Self.reachMinutes) * 60
        let held = min(max(moment, now.addingTimeInterval(-reach)), now.addingTimeInterval(reach))
        target = Int((held.timeIntervalSince(TimeMath.topOfMinute(now)) / 60).rounded()) == 0 ? nil : held
        windowShift = target == nil ? 0 : shift(at: now)
        // One tick on the trackpad per hour passed, as the scrubber gives on iPhone.
        if offsetMinutes(at: now).floorHours != oldHour {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func announce(_ text: String) {
        notice = text
        AccessibilityNotification.Announcement(text).post()
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    private static var initialSelection: Set<City.ID> {
        #if DEBUG
        // Screenshot hook: -demoSelect tokyo
        return Set(UserDefaults.standard.string(forKey: "demoSelect").map { [$0] } ?? [])
        #else
        return []
        #endif
    }

    private static var initialShowPicker: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "demoShowPicker")
        #else
        return false
        #endif
    }

    private static var initialShowFlight: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "demoShowFlight")
        #else
        return false
        #endif
    }
}

private extension Int {
    /// Whole hours, rounded toward minus infinity: −1 for −15 minutes, so crossing zero ticks too.
    var floorHours: Int { Int((Double(self) / 60).rounded(.down)) }
}

/// Publishes the time at every minute boundary, and at once when the clock, the time zone or the
/// locale changes or the Mac wakes: the app can run for days behind its menu bar item.
@MainActor
final class MinuteClock: ObservableObject {
    @Published private(set) var now = Date()

    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    init() {
        schedule()
        let refresh: @Sendable (Notification) -> Void = { [weak self] note in
            MainActor.assumeIsolated {
                if note.name == NSLocale.currentLocaleDidChangeNotification { TimeMath.resetFormatters() }
                self?.refresh()
            }
        }
        let names: [Notification.Name] = [
            .NSSystemClockDidChange, .NSSystemTimeZoneDidChange, NSLocale.currentLocaleDidChangeNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: refresh))
        }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh))
    }

    private func refresh() {
        now = Date()
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        let next = TimeMath.topOfMinute(Date()).addingTimeInterval(60)
        let timer = Timer(fire: next, interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.now = Date() }
        }
        // Common modes: keep ticking while a menu is open or a timeline is being dragged.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

extension City {
    /// "Today, +8h" for the moment `date`; Local Time names its time zone instead of an offset.
    func contextLine(at date: Date, now: Date, shortZone: Bool = false) -> String {
        let zone = timeZone
        let day = TimeMath.dayLabel(TimeMath.dayOffset(date, zone, today: now))
        let detail = isLocal ? TimeMath.zoneName(zone, at: date, short: shortZone) : TimeMath.offsetLabel(date, zone)
        return TimeMath.dayAndZone(day, detail)
    }
}

extension CityStore {
    /// Changes the list and registers the undo of that change (and the redo of the undo).
    func change(undo manager: UndoManager?, _ body: (CityStore) -> Void) {
        let before = cities
        body(self)
        let after = cities
        guard before != after else { return }
        registerRestore(of: before, redo: after, with: manager)
    }

    private func registerRestore(of list: [City], redo: [City], with manager: UndoManager?) {
        manager?.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                store.restore(list)
                store.registerRestore(of: redo, redo: list, with: manager)
            }
        }
    }
}
