import AppKit
import SwiftUI

/// The app's long-lived state, shared by the window, the menu bar item and the Dock menu.
@MainActor
final class AppModel {
    static let shared = AppModel()

    let store = CityStore()
    let clock = MinuteClock()
    let window = WindowModel()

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

/// What the main window is showing: the previewed moment and the selected rows.
@MainActor
final class WindowModel: ObservableObject {
    /// Minutes from now chosen on a timeline; 0 means live time.
    @Published var offsetMinutes: Int = WindowModel.initialOffset
    @Published var selection: Set<City.ID> = WindowModel.initialSelection
    @Published var showingPicker = WindowModel.initialShowPicker

    var isPreviewing: Bool { offsetMinutes != 0 }

    func shift(by minutes: Int) {
        offsetMinutes = max(-TimelineScale.rangeMinutes, min(TimelineScale.rangeMinutes, offsetMinutes + minutes))
    }

    func reset() { offsetMinutes = 0 }

    /// Snaps a position along a timeline (0 at −12 hours, 1 at +12 hours) to the nearest step.
    func scrub(toFraction fraction: Double) {
        let minutes = (min(1, max(0, fraction)) - 0.5) * Double(2 * TimelineScale.rangeMinutes)
        offsetMinutes = Int((minutes / Double(TimelineScale.step)).rounded()) * TimelineScale.step
    }

    private static var initialOffset: Int {
        #if DEBUG
        return UserDefaults.standard.integer(forKey: "demoScrubMinutes")
        #else
        return 0
        #endif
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
