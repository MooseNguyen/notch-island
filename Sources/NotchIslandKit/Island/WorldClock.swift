import Foundation

enum WorldClock {
    /// Valid time zones for the stored identifiers, in order; unknown ones are skipped.
    static func zones(from identifiers: [String]) -> [TimeZone] {
        identifiers.compactMap(TimeZone.init(identifier:))
    }

    /// "Today", "Tomorrow" or "Yesterday": the date in `zone` compared with the date in `local`.
    static func dayLabel(in zone: TimeZone, relativeTo local: TimeZone, at now: Date) -> String {
        let days = dayNumber(of: now, in: zone) - dayNumber(of: now, in: local)
        switch days {
        case 0: return "Today"
        case 1...: return "Tomorrow"
        default: return "Yesterday"
        }
    }

    /// "+4h", "-1h30m" or "Same time": how far `zone` is ahead of `local` at `now`.
    static func offsetLabel(_ zone: TimeZone, relativeTo local: TimeZone, at now: Date) -> String {
        let seconds = zone.secondsFromGMT(for: now) - local.secondsFromGMT(for: now)
        guard seconds != 0 else { return "Same time" }
        let minutes = abs(seconds) / 60
        let sign = seconds > 0 ? "+" : "-"
        let hours = "\(minutes / 60)h"
        return minutes % 60 == 0 ? sign + hours : sign + hours + "\(minutes % 60)m"
    }

    private static func dayNumber(of date: Date, in zone: TimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        // Compare calendar dates, not instants: rebuild the date in UTC and count days.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return Int((utc.date(from: components) ?? date).timeIntervalSinceReferenceDate / 86_400)
    }

    /// "America/New_York" → "New York".
    static func cityName(_ identifier: String) -> String {
        (identifier.split(separator: "/").last.map(String.init) ?? identifier)
            .replacingOccurrences(of: "_", with: " ")
    }
}
