import Foundation

/// Layout of a month view: whole weeks, with blanks before the 1st and after the last day.
enum MonthGrid {
    /// One cell per slot, `nil` for blanks, a start-of-day date otherwise. Always whole weeks.
    static func cells(for month: Date, calendar: Calendar = .current) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<days.count {
            cells.append(calendar.date(byAdding: .day, value: offset, to: interval.start))
        }
        let trailing = (7 - cells.count % 7) % 7
        return cells + Array(repeating: nil, count: trailing)
    }

    /// One-letter weekday names starting at the calendar's first weekday.
    static func weekdayInitials(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
