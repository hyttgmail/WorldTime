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

    /// Where a whole-hour step takes a preview: `hours` from `base` (from the current hour when
    /// nothing is previewed), held within `range` of now. Nil, live time, on reaching the current
    /// hour. Anywhere in that hour counts: a preview set in the app need not sit on the hour, and
    /// its steps would never land on one exactly.
    static func steppedTarget(from base: Date?, hours: Int, now: Date, range: TimeInterval) -> Date? {
        let live = topOfHour(now)
        let wanted = (base ?? live).addingTimeInterval(TimeInterval(hours) * 3600)
        let next = min(max(wanted, live.addingTimeInterval(-range)), live.addingTimeInterval(range))
        return next >= live && next < live.addingTimeInterval(3600) ? nil : next
    }

    /// Hour field of a date template: "j" is the locale's own choice, which the Time Format
    /// setting can override with an explicit 12- or 24-hour field.
    private static var hourField: String {
        switch AppSettings.hourCycle {
        case .system: return "j"
        case .twelve: return "h"
        case .twentyFour: return "H"
        }
    }

    /// The locale times are formatted in. With the setting on System it is the user's own, device
    /// switches included. A 12- or 24-hour choice needs a locale that spells the hour cycle out:
    /// a formatter on the user's own locale applies the device's 24-Hour Time switch on top of
    /// any pattern, an explicit "h" included, and the choice would do nothing on such a device.
    private static var formatLocale: Locale {
        switch AppSettings.hourCycle {
        case .system: return .current
        case .twelve: return locale(hourCycle: .oneToTwelve)
        case .twentyFour: return locale(hourCycle: .zeroToTwentyThree)
        }
    }

    private static func locale(hourCycle: Locale.HourCycle) -> Locale {
        var components = Locale.Components(locale: .current)
        components.hourCycle = hourCycle
        return Locale(components: components)
    }

    /// The locale's hour pattern without its quoted literals: "h a", "HH" (German "HH 'Uhr'"),
    /// "B h" (Hindi, Urdu and Chinese in Taiwan name the part of the day instead of AM/PM).
    private static var hourPattern: String {
        (DateFormatter.dateFormat(fromTemplate: hourField, options: 0, locale: formatLocale) ?? "")
            .replacingOccurrences(of: "'[^']*'", with: "", options: .regularExpression)
    }

    /// Whether times are shown on a 12-hour clock: the Time Format setting, or the user's locale.
    static var uses12Hour: Bool {
        switch AppSettings.hourCycle {
        case .twelve: return true
        case .twentyFour: return false
        case .system:
            let pattern = hourPattern
            return pattern.contains("h") || pattern.contains("K")
        }
    }

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cache: [String: DateFormatter] = [:]

    private static func formatter(_ format: String, _ tz: TimeZone, template: Bool) -> DateFormatter {
        // The hour cycle is part of the key: a template resolves differently once the setting changes.
        let key = "\(format)|\(tz.identifier)|\(template)|\(AppSettings.hourCycle.rawValue)"
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.locale = formatLocale
        f.timeZone = tz
        if template { f.setLocalizedDateFormatFromTemplate(format) } else { f.dateFormat = format }
        cache[key] = f
        return f
    }

    /// Drops the cached formatters. An iOS app restarts when the locale changes; the Mac app runs for
    /// days and calls this when the user switches between 12- and 24-hour time.
    static func resetFormatters() {
        cacheLock.lock()
        cache.removeAll()
        cacheLock.unlock()
    }

    /// "9:41" in 12-hour locales, "21:41" in 24-hour locales (no AM/PM marker).
    static func clock(_ date: Date, _ tz: TimeZone) -> String {
        formatter(uses12Hour ? "h:mm" : "HH:mm", tz, template: false).string(from: date)
    }

    /// "AM"/"PM" (or "上午"/"下午", or the part of the day where the locale names that: Hindi
    /// "शाम"); empty in 24-hour locales.
    static func meridiem(_ date: Date, _ tz: TimeZone) -> String {
        guard uses12Hour else { return "" }
        let pattern = hourPattern
        let symbol = pattern.contains("B") ? "B" : (pattern.contains("b") ? "b" : "a")
        return formatter(symbol, tz, template: false).string(from: date)
    }

    /// Full localized short time, e.g. "9:41 PM" or "下午9:41" or "21:41".
    static func shortTime(_ date: Date, _ tz: TimeZone) -> String {
        formatter(hourField + "mm", tz, template: true).string(from: date)
    }

    /// "Fri, Nov 27" in the locale's order and words.
    static func shortDate(_ date: Date, _ tz: TimeZone) -> String {
        formatter("EEEMMMd", tz, template: true).string(from: date)
    }

    /// The user's locale with the hour cycle in force spelled out, for whatever formats times by
    /// itself: a date picker, the Live Activity's self-updating text.
    static var settingLocale: Locale {
        locale(hourCycle: uses12Hour ? .oneToTwelve : .zeroToTwentyThree)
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

    // MARK: Day words, signed numbers and durations
    // All system-formatted, so every language gets its own words, digits and units.

    private static let relativeDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = .current
        f.timeZone = .autoupdatingCurrent
        f.dateStyle = .medium
        f.timeStyle = .none
        f.doesRelativeDateFormatting = true
        // Finnish, French and others write these words in lower case mid-sentence; ours start a line.
        f.formattingContext = .beginningOfSentence
        return f
    }()

    /// "Today" / "Tomorrow" / "Yesterday" in the system's words; days further away as "+2" / "−2".
    static func dayLabel(_ offset: Int) -> String {
        // The relative formatter spells out a full date beyond these three days.
        guard abs(offset) <= 1 else { return signed(offset) }
        // Calendar arithmetic rather than 86,400 seconds: a day is 23 or 25 hours long at a DST change.
        let day = Calendar.autoupdatingCurrent.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return relativeDay.string(from: day)
    }

    /// The locale's plus and minus signs; a hyphen-minus becomes a true minus sign. Right-to-left
    /// locales include a mark that keeps the sign on the correct side of the number, and Hebrew's
    /// is a left-to-right mark: a label that starts with it ("+3 שע׳ ו15 דק׳") would be laid out
    /// left to right, so those languages lead with a right-to-left mark.
    private static let signs: (plus: String, minus: String) = {
        let f = NumberFormatter()
        f.locale = .current
        let lead = Locale.current.language.characterDirection == .rightToLeft ? "\u{200F}" : ""
        return (lead + (f.plusSign ?? "+"), lead + (f.minusSign ?? "−").replacingOccurrences(of: "-", with: "−"))
    }()

    /// "+1" / "−2" in the locale's digits.
    static func signed(_ value: Int) -> String {
        (value < 0 ? signs.minus : signs.plus) + abs(value).formatted(.number.grouping(.never))
    }

    /// Offset from the device time zone at `date`, e.g. "+8h", "−9:30", "±0".
    static func offsetLabel(_ date: Date, _ tz: TimeZone, reference: TimeZone = .current) -> String {
        let diff = tz.secondsFromGMT(for: date) - reference.secondsFromGMT(for: date)
        if diff == 0 { return "±" + 0.formatted() }
        let sign = diff > 0 ? signs.plus : signs.minus
        let span = Duration.seconds(abs(diff))
        // Whole hours read "8h" / "8小时" / "8 ч"; half- and quarter-hour zones stay compact as "9:30".
        if diff % 3600 == 0 { return sign + span.formatted(.units(allowed: [.hours], width: .narrow)) }
        return sign + span.formatted(.time(pattern: .hourMinute))
    }

    /// Human description of how far `target` is from `now`, e.g. "+3h 15m", "−45m".
    static func deltaLabel(from now: Date, to target: Date) -> String {
        let minutes = Int((target.timeIntervalSince(now) / 60).rounded())
        if minutes == 0 { return String(localized: "Now") }
        let sign = minutes > 0 ? signs.plus : signs.minus
        return sign + Duration.seconds(abs(minutes) * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    /// The zone's own name, "Pacific Time"; `short` gives the compact "PST" / "GMT-8" for the
    /// languages that name a zone at length ("Nordamerikanische Westküstenzeit").
    static func zoneName(_ tz: TimeZone, at date: Date, short: Bool = false) -> String {
        let style: NSTimeZone.NameStyle = !short ? .generic
            : (tz.isDaylightSavingTime(for: date) ? .shortDaylightSaving : .shortStandard)
        return tz.localizedName(for: style, locale: .current) ?? tz.identifier
    }

    /// "Today, +8h": a day word and a time difference (or a time zone name), joined with the
    /// language's own separator.
    static func dayAndZone(_ day: String, _ zone: String) -> String {
        // Not an interpolated String(localized:): in right-to-left languages that wraps each argument
        // in a bidi isolate, leaving no letter outside them to give the line its direction, and the
        // two halves come out in left-to-right order.
        String(format: NSLocalizedString("%@, %@", comment: "A day and a time difference, e.g. “Today, +8h”"), day, zone)
    }
}
