import Foundation

/// Pure time helpers shared by the app and widgets.
enum TimeMath {
    static func topOfHour(_ date: Date, in tz: TimeZone = .current) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal.dateInterval(of: .hour, for: date)?.start ?? date
    }

    static func topOfMinute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    /// Whether the user's locale shows a 12-hour clock.
    static var uses12Hour: Bool {
        (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
    }

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cache: [String: DateFormatter] = [:]

    private static func formatter(_ format: String, _ tz: TimeZone, template: Bool) -> DateFormatter {
        let key = "\(format)|\(tz.identifier)|\(template)"
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.locale = .current
        f.timeZone = tz
        if template { f.setLocalizedDateFormatFromTemplate(format) } else { f.dateFormat = format }
        cache[key] = f
        return f
    }

    /// "9:41" in 12-hour locales, "21:41" in 24-hour locales (no AM/PM marker).
    static func clock(_ date: Date, _ tz: TimeZone) -> String {
        formatter(uses12Hour ? "h:mm" : "HH:mm", tz, template: false).string(from: date)
    }

    /// "AM"/"PM" (or "上午"/"下午"); empty in 24-hour locales.
    static func meridiem(_ date: Date, _ tz: TimeZone) -> String {
        guard uses12Hour else { return "" }
        return formatter("a", tz, template: false).string(from: date)
    }

    /// Full localized short time, e.g. "9:41 PM" or "下午9:41" or "21:41".
    static func shortTime(_ date: Date, _ tz: TimeZone) -> String {
        formatter("jmm", tz, template: true).string(from: date)
    }

    /// Hour label for timeline ticks: "9" / "21".
    static func hourTick(_ date: Date, _ tz: TimeZone = .current) -> String {
        formatter(uses12Hour ? "h" : "H", tz, template: false).string(from: date)
    }

    static func hour(_ date: Date, _ tz: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal.component(.hour, from: date)
    }

    /// Simple daylight heuristic: 06:00–17:59 counts as day.
    static func isDaytime(_ date: Date, _ tz: TimeZone) -> Bool {
        (6..<18).contains(hour(date, tz))
    }

    /// Days between the calendar date of `date` in `tz` and today's date in the device time zone.
    /// `today` is the real current time, so a scrubbed preview still reads "Tomorrow" correctly.
    static func dayOffset(_ date: Date, _ tz: TimeZone, today: Date, reference: TimeZone = .current) -> Int {
        func day(_ moment: Date, _ zone: TimeZone) -> DateComponents {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = zone
            return cal.dateComponents([.year, .month, .day], from: moment)
        }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let a = utc.date(from: day(date, tz)), let b = utc.date(from: day(today, reference)) else { return 0 }
        return Int((a.timeIntervalSince(b) / 86_400).rounded())
    }

    static func dayLabel(_ offset: Int) -> String {
        switch offset {
        case 0: return String(localized: "Today")
        case 1: return String(localized: "Tomorrow")
        case -1: return String(localized: "Yesterday")
        default: return offset > 0 ? "+\(offset)" : "\(offset)"
        }
    }

    /// Offset from the device time zone at `date`, e.g. "+8h", "−9:30", "±0".
    static func offsetLabel(_ date: Date, _ tz: TimeZone, reference: TimeZone = .current) -> String {
        let diff = tz.secondsFromGMT(for: date) - reference.secondsFromGMT(for: date)
        if diff == 0 { return "±0" }
        let sign = diff > 0 ? "+" : "−"
        let minutes = abs(diff) / 60
        let h = minutes / 60, m = minutes % 60
        if m == 0 { return L10n.isChinese ? "\(sign)\(h)小时" : "\(sign)\(h)h" }
        return "\(sign)\(h):" + String(format: "%02d", m)
    }

    /// Human description of how far `target` is from `now`, e.g. "+3h 15m", "−45m".
    static func deltaLabel(from now: Date, to target: Date) -> String {
        let minutes = Int((target.timeIntervalSince(now) / 60).rounded())
        if minutes == 0 { return String(localized: "Now") }
        let sign = minutes > 0 ? "+" : "−"
        let h = abs(minutes) / 60, m = abs(minutes) % 60
        if L10n.isChinese {
            switch (h, m) {
            case (0, _): return "\(sign)\(m) 分钟"
            case (_, 0): return "\(sign)\(h) 小时"
            default: return "\(sign)\(h) 小时 \(m) 分"
            }
        }
        switch (h, m) {
        case (0, _): return "\(sign)\(m)m"
        case (_, 0): return "\(sign)\(h)h"
        default: return "\(sign)\(h)h \(m)m"
        }
    }
}
