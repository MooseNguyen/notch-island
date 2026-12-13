import Testing
@testable import NotchIslandKit

struct MonthGridTests {
    // 1 December 2026 is a Tuesday.
    let december = utc(2026, 12, 13, 12, 0)

    @Test func sundayFirstWeek() {
        let cal = calendar(in: "UTC", firstWeekday: 1)
        let cells = MonthGrid.cells(for: december, calendar: cal)
        #expect(cells.count == 35)
        #expect(cells.prefix(3).map { dayNumber($0, in: cal) } == [nil, nil, 1])
        #expect(dayNumber(cells[32], in: cal) == 31)
        #expect(cells[33] == nil && cells[34] == nil)
    }

    @Test func mondayFirstWeek() {
        let cal = calendar(in: "UTC", firstWeekday: 2)
        let cells = MonthGrid.cells(for: december, calendar: cal)
        #expect(cells.count == 35)
        #expect(cells.prefix(2).map { dayNumber($0, in: cal) } == [nil, 1])
    }

    @Test func weekdayInitialsFollowFirstWeekday() {
        #expect(MonthGrid.weekdayInitials(calendar: calendar(in: "UTC", firstWeekday: 2)).first == "M")
        #expect(MonthGrid.weekdayInitials(calendar: calendar(in: "UTC", firstWeekday: 1)).first == "S")
    }
}
