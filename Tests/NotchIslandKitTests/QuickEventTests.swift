import Testing
@testable import NotchIslandKit

struct QuickEventParserTests {
    @Test func titleAndTimeFromOneSentence() throws {
        let draft = try #require(QuickEvent.parse("Lunch tomorrow 12:30"))
        #expect(draft.title == "Lunch")
        #expect(draft.start == localDate(daysFromToday: 1, hour: 12, minute: 30))
        #expect(minutesBetween(draft.start, draft.end) == 60)
        #expect(!draft.isAllDay)
    }

    @Test func connectorWordsAreDropped() throws {
        let draft = try #require(QuickEvent.parse("Call mom at 9am tomorrow"))
        #expect(draft.title == "Call mom")
        #expect(draft.start == localDate(daysFromToday: 1, hour: 9, minute: 0))
    }

    @Test func aTimeRangeSetsTheLength() throws {
        let draft = try #require(QuickEvent.parse("Team sync 3-4pm"))
        #expect(draft.title == "Team sync")
        #expect(draft.start == localDate(daysFromToday: 0, hour: 15, minute: 0))
        #expect(minutesBetween(draft.start, draft.end) == 60)
    }

    @Test func aDateWithoutTimeIsAllDay() throws {
        let draft = try #require(QuickEvent.parse("Dentist Friday"))
        #expect(draft.title == "Dentist")
        #expect(draft.isAllDay)
        #expect(weekday(of: draft.start) == 6)
        #expect(isStartOfDay(draft.start))
        #expect(minutesBetween(draft.start, draft.end) == 24 * 60)
    }

    @Test func wordsAfterTheDateStayInTheTitle() throws {
        let draft = try #require(QuickEvent.parse("Standup tomorrow at 10"))
        #expect(draft.title == "Standup")
        #expect(draft.start == localDate(daysFromToday: 1, hour: 10, minute: 0))
    }

    @Test func noTitleMeansNewEvent() throws {
        let draft = try #require(QuickEvent.parse("tomorrow 9am"))
        #expect(draft.title == "New event")
    }

    @Test func nothingToAdd() {
        #expect(QuickEvent.parse("Hello world") == nil)
        #expect(QuickEvent.parse("   ") == nil)
        #expect(QuickEvent.parse(String(repeating: "a", count: 290) + " tomorrow 9am") == nil)
    }
}

struct QuickEventPreviewTests {
    let cal = calendar(in: "UTC")

    @Test func timedPreview() {
        let draft = QuickEventDraft(title: "Lunch", start: utc(2026, 12, 16, 12, 30), end: utc(2026, 12, 16, 13, 30), isAllDay: false)
        #expect(draft.preview(calendar: cal, locale: locale("en_GB")) == "Lunch · Wed 16 Dec, 12:30–13:30")
    }

    @Test func allDayPreview() {
        let draft = QuickEventDraft(title: "Dentist", start: utc(2026, 12, 18, 0, 0), end: utc(2026, 12, 19, 0, 0), isAllDay: true)
        #expect(draft.preview(calendar: cal, locale: locale("en_GB")) == "Dentist · Fri 18 Dec, all day")
    }

    @Test func endingAnotherDayShowsBothDays() {
        let draft = QuickEventDraft(title: "Night shift", start: utc(2026, 12, 16, 22, 0), end: utc(2026, 12, 17, 1, 0), isAllDay: false)
        #expect(draft.preview(calendar: cal, locale: locale("en_GB")) == "Night shift · Wed 16 Dec, 22:00 – Thu 17 Dec, 01:00")
    }
}
