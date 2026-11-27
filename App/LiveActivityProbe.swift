#if DEBUG
import ActivityKit
import os
import SwiftUI

/// PROBE, temporary: starts the Live Activity that shows which time texts advance by themselves.
/// From the toolbar button in debug builds, or at launch with `-startLiveActivityProbe YES`.
@MainActor
enum LiveActivityProbe {
    static func runIfRequested() {
        if UserDefaults.standard.bool(forKey: "startLiveActivityProbe") { start() }
    }

    static func start() {
        guard #available(iOS 18.0, *) else { return }
        let cities = SharedStore.cities.prefix(3).map {
            ClockActivityAttributes.ContentState.Entry(id: $0.id, name: $0.name, tzID: $0.timeZone.identifier)
        }
        let content = ActivityContent(state: ClockActivityAttributes.ContentState(cities: Array(cities)), staleDate: nil)
        Task {
            for activity in Activity<ClockActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            do {
                let activity = try Activity.request(attributes: ClockActivityAttributes(), content: content, pushType: nil)
                Logger(subsystem: "com.alphapengwang.worldtime", category: "probe").notice("Live Activity probe started: \(activity.id, privacy: .public)")
            } catch {
                Logger(subsystem: "com.alphapengwang.worldtime", category: "probe").error("Live Activity probe failed: \(String(describing: error), privacy: .public)")
            }
        }
    }
}
#endif
