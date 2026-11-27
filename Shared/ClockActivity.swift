#if os(iOS)
import ActivityKit
import Foundation

/// State of the Lock Screen Live Activity. Everything its view draws travels in here: a Live
/// Activity is rendered outside the app, so it must not depend on reading the shared defaults.
struct ClockActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        struct Entry: Codable, Hashable, Identifiable {
            let id: String
            let name: String
            let tzID: String

            var timeZone: TimeZone { TimeZone(identifier: tzID) ?? .current }
        }

        var cities: [Entry]
    }
}
#endif
