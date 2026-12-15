import CoreGraphics
import Testing
@testable import NotchIslandKit

struct FocusHistoryTests {
    let cal = calendar(in: "Asia/Ho_Chi_Minh")

    @Test func recordsSessionsPerLocalDay() {
        var history = FocusHistory()
        // 23:30 UTC on the 14th is 06:30 on the 15th in Ho Chi Minh City.
        history.record(minutes: 25, at: utc(2026, 12, 14, 23, 30), calendar: cal)
        history.record(minutes: 25, at: utc(2026, 12, 15, 3, 0), calendar: cal)
        history.record(minutes: 50, at: utc(2026, 12, 15, 18, 0), calendar: cal)  // 01:00 on the 16th
        #expect(history.day(of: utc(2026, 12, 15, 5, 0), calendar: cal) == FocusDay(day: "2026-12-15", sessions: 2, minutes: 50))
        #expect(history.day(of: utc(2026, 12, 15, 20, 0), calendar: cal) == FocusDay(day: "2026-12-16", sessions: 1, minutes: 50))
        #expect(history.day(of: utc(2026, 12, 1, 5, 0), calendar: cal) == FocusDay(day: "2026-12-01", sessions: 0, minutes: 0))
    }

    @Test func keepsThirtyDays() {
        var history = FocusHistory()
        history.record(minutes: 25, at: utc(2026, 11, 1, 5, 0), calendar: cal)
        history.record(minutes: 25, at: utc(2026, 11, 16, 5, 0), calendar: cal)
        history.record(minutes: 25, at: utc(2026, 12, 15, 5, 0), calendar: cal)
        #expect(history.days.map(\.day) == ["2026-11-16", "2026-12-15"])
        #expect(FocusHistory.keptDays == 30)
    }

    @Test func lastSevenDaysOldestFirstWithGaps() {
        var history = FocusHistory()
        history.record(minutes: 25, at: utc(2026, 12, 9, 5, 0), calendar: cal)
        history.record(minutes: 50, at: utc(2026, 12, 13, 5, 0), calendar: cal)
        history.record(minutes: 25, at: utc(2026, 12, 15, 5, 0), calendar: cal)
        let week = history.lastWeek(endingOn: utc(2026, 12, 15, 9, 0), calendar: cal)
        #expect(week.map(\.minutes) == [25, 0, 0, 0, 50, 0, 25])
        #expect(week.map(\.label) == ["W", "T", "F", "S", "S", "M", "T"])
        #expect(week.map(\.isToday) == [false, false, false, false, false, false, true])
    }

    @Test func badMinutesAreIgnored() {
        var history = FocusHistory()
        history.record(minutes: 0, at: utc(2026, 12, 15, 5, 0), calendar: cal)
        history.record(minutes: -5, at: utc(2026, 12, 15, 5, 0), calendar: cal)
        #expect(history.days.isEmpty)
    }

    @Test func summary() {
        #expect(FocusHistory.summary(FocusDay(day: "x", sessions: 3, minutes: 75)) == "Today: 75 min · 3 sessions")
        #expect(FocusHistory.summary(FocusDay(day: "x", sessions: 1, minutes: 25)) == "Today: 25 min · 1 session")
        #expect(FocusHistory.summary(FocusDay(day: "x", sessions: 0, minutes: 0)) == "No focus sessions yet today")
    }
}

struct FocusHistoryStoreTests {
    @Test func savesAndLoads() {
        let file = makeTemporaryDirectory().appendingPathComponent("focus-history.json")
        let store = FocusHistoryStore(file: file)
        #expect(store.load() == FocusHistory())
        var history = FocusHistory()
        history.record(minutes: 25, at: utc(2026, 12, 15, 5, 0), calendar: calendar(in: "UTC"))
        store.save(history)
        #expect(FocusHistoryStore(file: file).load() == history)
    }

    @Test func aDamagedFileStartsOver() {
        let directory = makeTemporaryDirectory()
        let file = makeFile(named: "focus-history.json", in: directory)
        writeText("{not json", to: file)
        #expect(FocusHistoryStore(file: file).load() == FocusHistory())
    }

    @Test func timerTabIsWiderForTheChart() {
        #expect(NotchMetrics.contentSize(for: .timer, jsonExpanded: false, screenWidth: 1512) == CGSize(width: 860, height: 140))
    }
}

struct PomodoroHistoryTests {
    @Test func aFinishedFocusSessionIsRecordedAndSaved() {
        let file = makeTemporaryDirectory().appendingPathComponent("focus-history.json")
        let settings = AppSettings(defaults: freshDefaults())
        let service = PomodoroService(settings: settings, activities: LiveActivityCenter(), historyStore: FocusHistoryStore(file: file))
        service.start()
        let minutes = settings.focusMinutes
        service.tick(at: secondsFromNow(Double(minutes * 60 + 1)))
        #expect(service.today.sessions == 1)
        #expect(service.today.minutes == minutes)
        #expect(FocusHistoryStore(file: file).load() == service.history)
        service.stop()
    }

    @Test func skippedFocusIsNotRecorded() {
        let file = makeTemporaryDirectory().appendingPathComponent("focus-history.json")
        let service = PomodoroService(settings: AppSettings(defaults: freshDefaults()), activities: LiveActivityCenter(), historyStore: FocusHistoryStore(file: file))
        service.start()
        service.skip()
        service.stop()
        #expect(service.today.sessions == 0)
    }
}
