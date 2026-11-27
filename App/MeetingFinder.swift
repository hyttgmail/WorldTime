import Foundation

/// Finds the hour at which the listed cities overlap best in working and waking hours.
enum MeetingFinder {
    /// 09:00–17:59 is working time, 06:00–08:59 and 18:00–21:59 waking time, the rest is night.
    static func score(hour: Int) -> Int {
        switch hour {
        case 9..<18: return 3
        case 6..<9, 18..<22: return 2
        default: return -3
        }
    }

    /// The best whole hour from the current one up to 23 hours ahead; the earliest wins a tie.
    /// The current hour stands for "now". Only the future is searched: an hour that has passed
    /// is no use for a meeting.
    static func bestHour(for cities: [City], now: Date) -> Date {
        let start = TimeMath.topOfHour(now)
        var best = start
        var bestScore = Int.min
        for step in 0..<24 {
            let candidate = start.addingTimeInterval(TimeInterval(step) * 3600)
            let total = cities.reduce(0) { $0 + score(hour: TimeMath.hour(candidate, $1.timeZone)) }
            if total > bestScore {
                best = candidate
                bestScore = total
            }
        }
        return best
    }
}
