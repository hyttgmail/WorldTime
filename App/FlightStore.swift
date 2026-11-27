import SwiftUI

/// One flight between two cities of the list: when it leaves, how long it takes, and so when it
/// lands on the clock of the place it lands in. Kept in the app only; widgets do not use it.
struct FlightPlan: Codable, Equatable {
    /// Whether the flight is shown above the list.
    var isShown = false
    var fromID = ""
    var toID = ""
    var departure = TimeMath.topOfHour(Date()).addingTimeInterval(3600)
    var durationMinutes = 120

    var arrival: Date { departure.addingTimeInterval(TimeInterval(durationMinutes) * 60) }
}

struct FlightRoute {
    let from: City
    let to: City
    let plan: FlightPlan

    var departure: Date { plan.departure }
    var arrival: Date { plan.arrival }

    /// Days between the date of landing there and the date of leaving here, each on its own clock.
    var dayDifference: Int {
        TimeMath.dayOffset(arrival, to.timeZone, today: departure, reference: from.timeZone)
    }

    /// "11h 30m" in the system's words.
    var durationText: String {
        Duration.seconds(plan.durationMinutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }
}

@MainActor
final class FlightStore: ObservableObject {
    private static let key = "flightPlan"

    @Published var plan: FlightPlan {
        didSet {
            if let data = try? JSONEncoder().encode(plan) { UserDefaults.standard.set(data, forKey: Self.key) }
        }
    }

    init() {
        let stored = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(FlightPlan.self, from: $0) }
        var plan = stored ?? FlightPlan()
        #if DEBUG
        // Screenshot hook: -demoFlight tokyo,london,690 (from, to, minutes; leaves at the next hour).
        if let parts = UserDefaults.standard.string(forKey: "demoFlight")?.split(separator: ",").map(String.init), parts.count == 3 {
            plan = FlightPlan(isShown: true, fromID: parts[0], toID: parts[1], durationMinutes: Int(parts[2]) ?? 120)
        }
        #endif
        self.plan = plan
    }

    /// The flight between two different cities that are both in the list, if it is complete.
    func route(in cities: [City]) -> FlightRoute? {
        guard plan.fromID != plan.toID,
              let from = cities.first(where: { $0.id == plan.fromID }),
              let to = cities.first(where: { $0.id == plan.toID }) else { return nil }
        return FlightRoute(from: from, to: to, plan: plan)
    }

    /// The route to show above the list: switched on, complete, and not long over.
    func shownRoute(in cities: [City], now: Date) -> FlightRoute? {
        guard plan.isShown, let route = route(in: cities),
              now < route.arrival.addingTimeInterval(24 * 3600) else { return nil }
        return route
    }

    /// Points the plan at cities of the list when it names one that has left it.
    func fill(from cities: [City]) {
        guard cities.count >= 2 else { return }
        var next = plan
        if !cities.contains(where: { $0.id == next.fromID }) { next.fromID = cities[0].id }
        if next.toID == next.fromID || !cities.contains(where: { $0.id == next.toID }) {
            next.toID = cities.first { $0.id != next.fromID }?.id ?? next.toID
        }
        if next != plan { plan = next }
    }
}
