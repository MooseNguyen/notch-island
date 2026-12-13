import Testing
@testable import NotchIslandKit

struct CalendarAgendaTests {
    func event(_ title: String, start: Double, end: Double, allDay: Bool = false) -> EventSnapshot {
        EventSnapshot(id: title, title: title, start: date(start), end: date(end), isAllDay: allDay)
    }

    @Test func deniedStateMessage() {
        #expect(CalendarAgenda.message(for: .denied) == "Grant calendar access in System Settings › Privacy & Security › Calendars.")
        #expect(CalendarAgenda.message(for: .notDetermined) == "Allow calendar access to see today's events.")
        #expect(CalendarAgenda.message(for: .granted) == nil)
    }

    @Test func nextMeetingSkipsEndedAndAllDay() {
        let events = [
            event("ended", start: 0, end: 100),
            event("holiday", start: 0, end: 86_400, allDay: true),
            event("later", start: 900, end: 1_200),
            event("soon", start: 300, end: 600),
        ]
        #expect(CalendarAgenda.nextMeeting(events: events, now: date(150))?.title == "soon")
    }

    @Test func inProgressMeetingCounts() {
        let events = [event("now", start: 100, end: 400), event("later", start: 900, end: 1_200)]
        #expect(CalendarAgenda.nextMeeting(events: events, now: date(200))?.title == "now")
    }

    @Test func noMeetingsLeft() {
        #expect(CalendarAgenda.nextMeeting(events: [event("ended", start: 0, end: 10)], now: date(50)) == nil)
    }

    @Test func meetingWingWindow() {
        let meeting = event("m", start: 1_000, end: 2_000)
        #expect(CalendarAgenda.showsWing(for: meeting, now: date(399)) == false)
        #expect(CalendarAgenda.showsWing(for: meeting, now: date(400)) == true)
        #expect(CalendarAgenda.showsWing(for: meeting, now: date(1_300)) == true)
        #expect(CalendarAgenda.showsWing(for: meeting, now: date(1_301)) == false)
    }
}

struct SystemStatsTests {
    @Test func cpuPercentFromTickDeltas() {
        let previous = CPUTicks(user: 100, system: 50, idle: 850, nice: 0)
        let current = CPUTicks(user: 130, system: 70, idle: 900, nice: 0)
        #expect(CPUTicks.usagePercent(from: previous, to: current) == 50)
    }

    @Test func cpuPercentWithNoElapsedTicksIsZero() {
        let ticks = CPUTicks(user: 1, system: 1, idle: 1, nice: 0)
        #expect(CPUTicks.usagePercent(from: ticks, to: ticks) == 0)
    }
}

struct WorldClockTests {
    @Test func invalidZonesSkipped() {
        #expect(WorldClock.zones(from: ["Asia/Tokyo", "Mars/Olympus", "Europe/Paris"]).map(\.identifier) == ["Asia/Tokyo", "Europe/Paris"])
    }

    @Test func cityNameFromIdentifier() {
        #expect(WorldClock.cityName("America/New_York") == "New York")
        #expect(WorldClock.cityName("UTC") == "UTC")
    }
}
