import Foundation

enum CalendarAuth: Equatable { case notDetermined, denied, granted }

/// A calendar event copied out of EventKit, so logic and views don't hold EKEvent.
struct EventSnapshot: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    /// A video-call link, only from a known meeting service (see `MeetingLink`).
    var joinURL: URL? = nil
}

struct ReminderSnapshot: Identifiable, Equatable {
    let id: String
    let title: String
    let due: Date?
}

enum CalendarAgenda {
    /// The meeting wing appears this long before a meeting starts…
    static let wingLeadTime: TimeInterval = 600
    /// …and stays this long after it starts.
    static let wingGraceTime: TimeInterval = 300

    /// "in 12h 35m", "in 5m", or "Now" once the meeting has started. Minutes round up.
    static func countdown(to start: Date, now: Date) -> String {
        let seconds = start.timeIntervalSince(now)
        guard seconds > 0 else { return "Now" }
        let minutes = Int((seconds / 60).rounded(.up))
        return minutes >= 60 ? "in \(minutes / 60)h \(minutes % 60)m" : "in \(minutes)m"
    }

    static func message(for auth: CalendarAuth) -> String? {
        switch auth {
        case .notDetermined: return "Allow calendar access to see today's events."
        case .denied: return "Grant calendar access in System Settings › Privacy & Security › Calendars."
        case .granted: return nil
        }
    }

    /// The earliest timed event that hasn't ended yet (an in-progress one counts).
    static func nextMeeting(events: [EventSnapshot], now: Date) -> EventSnapshot? {
        events
            .filter { !$0.isAllDay && $0.end > now }
            .min { $0.start < $1.start }
    }

    /// True once `now` falls on a different calendar day than the loaded agenda.
    static func needsReload(loadedDay: Date, now: Date, timeZoneIdentifier: String? = nil) -> Bool {
        var calendar = Calendar.current
        if let timeZoneIdentifier, let zone = TimeZone(identifier: timeZoneIdentifier) { calendar.timeZone = zone }
        return !calendar.isDate(loadedDay, inSameDayAs: now)
    }

    static func showsWing(for event: EventSnapshot, now: Date) -> Bool {
        let startsIn = event.start.timeIntervalSince(now)
        return startsIn <= wingLeadTime && startsIn >= -wingGraceTime
    }
}
