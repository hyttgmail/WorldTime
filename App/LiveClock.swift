import ActivityKit
import os
import SwiftUI

/// App-side owner of the Lock Screen Live Activity: starts and ends it, and redraws it when the
/// list or a setting it shows has changed. Its buttons work on their own (`ClockActivity`).
@MainActor
final class LiveClock: ObservableObject {
    @Published private(set) var isRunning = false
    private var watchers: [String: Task<Void, Never>] = [:]
    private static let log = Logger(subsystem: "com.alphapengwang.worldtime", category: "activity")

    init() {
        sync()
    }

    #if DEBUG
    private var demoPending = UserDefaults.standard.bool(forKey: "demoLiveActivity")

    /// Test hook: -demoLiveActivity YES starts a fresh one. Called once the app is in front: a
    /// request made earlier, while it is still launching, is refused.
    func startDemoIfRequested() {
        guard demoPending else { return }
        demoPending = false
        Task {
            await endAll()
            start()
        }
    }
    #endif

    /// The Live Activity needs iOS 18 (see `ClockLiveActivity`) and the user's permission.
    var isAvailable: Bool {
        guard #available(iOS 18.0, *) else { return false }
        return ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func setRunning(_ on: Bool) {
        if on { start() } else { Task { await endAll() } }
    }

    /// The ones still showing live content. One that has ended stays in the system's list, and
    /// on the Lock Screen, for a while: it does not count as running.
    private var running: [Activity<ClockActivityAttributes>] {
        Activity<ClockActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    /// iOS ends a Live Activity eight hours after it started. Coming back to the app replaces one
    /// that has run a while with a new one, so the eight hours start again (Settings says so).
    /// Not on every return: pulling down Control Center also leaves the app and comes back.
    func renewIfOld(now: Date = .now) {
        guard let activity = running.first,
              now.timeIntervalSince(activity.attributes.started) >= Self.renewAfter else { return }
        replace(keeping: activity.content.state)
    }

    private static var renewAfter: TimeInterval {
        #if DEBUG
        // Test hook: -demoActivityRenewSeconds 5
        let seconds = UserDefaults.standard.double(forKey: "demoActivityRenewSeconds")
        if seconds > 0 { return seconds }
        #endif
        return 15 * 60
    }

    /// The system ends a Live Activity after eight hours, and the user can remove it: look again.
    func sync() {
        let activities = running
        isRunning = !activities.isEmpty
        for activity in activities where watchers[activity.id] == nil {
            watchers[activity.id] = Task { [weak self] in
                for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
                    break
                }
                self?.watchers[activity.id] = nil
                self?.sync()
            }
        }
    }

    /// The list or a setting changed, or the app came back: draw with what holds now.
    func refresh() {
        guard isRunning else { return }
        Task {
            for activity in running {
                await activity.update(ClockActivity.content(ClockActivity.state(keeping: activity.content.state)))
            }
        }
    }

    private func start() {
        guard isAvailable, running.isEmpty else { return sync() }
        replace(keeping: nil)
    }

    /// Starts a new one, then ends the one it replaces, so a refused request leaves that one running.
    private func replace(keeping old: ClockActivityAttributes.ContentState?) {
        Task {
            let previous = running
            // Clear one that has ended but is still listed: it would sit beside the new one.
            for activity in Activity<ClockActivityAttributes>.activities where !previous.contains(where: { $0.id == activity.id }) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            do {
                let attributes = ClockActivityAttributes(started: .now)
                let new = try Activity.request(attributes: attributes, content: ClockActivity.content(ClockActivity.state(keeping: old)), pushType: nil)
                for activity in previous { await activity.end(nil, dismissalPolicy: .immediate) }
                Self.log.notice("Live Activity \(previous.isEmpty ? "started" : "renewed", privacy: .public): \(new.id, privacy: .public)")
            } catch {
                // Not allowed just now (the app is not in front, or the system's limit is reached).
                Self.log.notice("Live Activity not started: \(String(describing: error), privacy: .public)")
            }
            sync()
        }
    }

    private func endAll() async {
        for activity in Activity<ClockActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        sync()
    }
}
