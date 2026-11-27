#if os(iOS)
import ActivityKit
import AppIntents
import Foundation
import WidgetKit

/// State of the Lock Screen Live Activity. Everything its view draws travels in here, so the view
/// depends on nothing but this value and the clock.
struct ClockActivityAttributes: ActivityAttributes {
    /// When it was started: iOS ends it eight hours later, and the app renews it before then.
    var started: Date

    struct ContentState: Codable, Hashable {
        struct Entry: Codable, Hashable, Identifiable {
            let id: String
            let name: String
            /// For the Dynamic Island, where a name does not fit.
            let shortName: String
            let tzID: String

            var timeZone: TimeZone { TimeZone(identifier: tzID) ?? .current }
        }

        var cities: [Entry]
        /// A moment previewed with the Live Activity's own buttons, and when that preview ends.
        /// It is not the app's preview: like the Lock Screen widgets, the Live Activity shows live
        /// time unless it is asked, there, for another.
        var target: Date?
        var expires: Date?
        /// The user's locale with the Time Format setting applied.
        var localeID: String
        /// Raw value of the accent colour chosen in Settings.
        var accent: String

        /// The previewed moment while its preview runs. The system's `isStale` says the same at
        /// the stale date, which is `expires`, and makes the view redraw then.
        func preview(isStale: Bool) -> Date? { isStale ? nil : target }
    }
}

enum ClockActivity {
    static let maxCities = 4

    /// How long a preview made on the Live Activity stays, as for a widget.
    static var previewLifetime: TimeInterval {
        #if DEBUG
        // Test hook: -demoActivityPreviewSeconds 20
        let seconds = UserDefaults.standard.double(forKey: "demoActivityPreviewSeconds")
        if seconds > 0 { return seconds }
        #endif
        return SharedStore.scrubLifetime
    }

    /// The state for the app's list and settings as they are now, keeping a preview still running.
    /// The cities are those a Lock Screen widget would take from the list.
    static func state(keeping old: ClockActivityAttributes.ContentState? = nil, now: Date = .now) -> ClockActivityAttributes.ContentState {
        let cities = WidgetLimits.listCities(for: .accessoryRectangular).prefix(maxCities).map {
            ClockActivityAttributes.ContentState.Entry(id: $0.id, name: $0.name, shortName: $0.shortName, tzID: $0.timeZone.identifier)
        }
        let keeps = (old?.expires ?? .distantPast) > now
        return ClockActivityAttributes.ContentState(
            cities: Array(cities),
            target: keeps ? old?.target : nil,
            expires: keeps ? old?.expires : nil,
            localeID: TimeMath.settingLocale.identifier,
            accent: AppSettings.accent.rawValue
        )
    }

    /// A preview goes stale when it expires: the system then redraws the view, which shows live time again.
    static func content(_ state: ClockActivityAttributes.ContentState) -> ActivityContent<ClockActivityAttributes.ContentState> {
        ActivityContent(state: state, staleDate: state.target == nil ? nil : state.expires)
    }

    /// Moves the Live Activity's preview by whole hours, by the rule the widgets step by.
    static func step(hours: Int, now: Date = .now) async {
        for activity in Activity<ClockActivityAttributes>.activities {
            var state = activity.content.state
            let base = (state.expires ?? .distantPast) > now ? state.target : nil
            state.target = TimeMath.steppedTarget(from: base, hours: hours, now: now, range: SharedStore.scrubRange)
            state.expires = state.target == nil ? nil : now.addingTimeInterval(previewLifetime)
            await activity.update(content(state))
        }
    }

    static func backToNow() async {
        for activity in Activity<ClockActivityAttributes>.activities {
            var state = activity.content.state
            state.target = nil
            state.expires = nil
            await activity.update(content(state))
        }
    }
}

// MARK: Buttons of the Live Activity (run in the app's process, which owns the activity)

struct ClockActivityShiftIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Shift Time" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Hours") var hours: Int

    init() {}
    init(hours: Int) { self.hours = hours }

    func perform() async throws -> some IntentResult {
        await ClockActivity.step(hours: hours)
        return .result()
    }
}

struct ClockActivityNowIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Back to Now" }
    static var isDiscoverable: Bool { false }

    init() {}

    func perform() async throws -> some IntentResult {
        await ClockActivity.backToNow()
        return .result()
    }
}
#endif
