import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// State shared between the app and the widget extension through the App Group.
enum SharedStore {
    static let appGroupID = "group.com.alphapengwang.worldtime"
    static let widgetKind = "WorldTimeWidget"

    /// How long a widget scrub stays before the widget falls back to live time.
    static let scrubLifetime: TimeInterval = 15 * 60

    private enum Key {
        static let cityIDs = "cityIDs"
        static let scrubTarget = "scrubTarget"
        static let scrubExpires = "scrubExpires"
        static let anchorID = "anchorID"
    }

    static var defaults: UserDefaults {
        #if os(macOS)
        // The Mac app has no widget extension to share with, so it has no App Group.
        return .standard
        #else
        return UserDefaults(suiteName: appGroupID) ?? .standard
        #endif
    }

    static var isAppGroupAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil
    }

    // MARK: Cities (unlimited, ordered; widgets take the first N by default)

    static var cityIDs: [String] {
        get { defaults.stringArray(forKey: Key.cityIDs) ?? CityCatalog.defaultIDs }
        set { defaults.set(newValue, forKey: Key.cityIDs) }
    }

    static var cities: [City] {
        cityIDs.compactMap(CityCatalog.city(id:))
    }

    // MARK: Anchor city

    /// The city whose clock the preview is read on: the scrubber's summary in the app, the hour
    /// strip in a widget. Nil means local time.
    static var anchorID: String? {
        get { defaults.string(forKey: Key.anchorID) }
        set { defaults.set(newValue, forKey: Key.anchorID) }
    }

    /// Tapping a city makes it the anchor; tapping the anchor again, or Local Time, clears it.
    static func toggleAnchor(_ cityID: String) {
        anchorID = (cityID == City.localID || cityID == anchorID) ? nil : cityID
    }

    // MARK: Preview shared by the app and the Home Screen widgets (never read by Lock Screen widgets)

    struct Scrub: Equatable {
        let target: Date
        let expires: Date
    }

    static func scrub(at date: Date = .now) -> Scrub? {
        let d = defaults
        guard let target = d.object(forKey: Key.scrubTarget) as? Date,
              let expires = d.object(forKey: Key.scrubExpires) as? Date,
              expires > date else { return nil }
        return Scrub(target: target, expires: expires)
    }

    static func setScrub(target: Date?, now: Date = .now) {
        let d = defaults
        if let target {
            d.set(target, forKey: Key.scrubTarget)
            d.set(now.addingTimeInterval(scrubLifetime), forKey: Key.scrubExpires)
        } else {
            d.removeObject(forKey: Key.scrubTarget)
            d.removeObject(forKey: Key.scrubExpires)
        }
    }

    /// How far a preview may be from now, in the app and in the widgets alike.
    static let scrubRange: TimeInterval = 24 * 3600

    /// Moves the scrub by whole hours, starting from live time when no scrub is active.
    static func shiftScrub(hours: Int, now: Date = .now) {
        let live = TimeMath.topOfHour(now)
        let base = scrub(at: now)?.target ?? live
        let wanted = base.addingTimeInterval(TimeInterval(hours) * 3600)
        let next = min(max(wanted, live.addingTimeInterval(-scrubRange)), live.addingTimeInterval(scrubRange))
        // Back to live on reaching the current hour. Anywhere in that hour counts: a target set in
        // the app need not sit on the hour, and its steps would never land on one exactly.
        if next >= live, next < live.addingTimeInterval(3600) {
            setScrub(target: nil)
        } else {
            setScrub(target: next, now: now)
        }
    }

    static func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
