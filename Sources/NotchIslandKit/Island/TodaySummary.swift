import Foundation

/// Counts for the Island tab's "Today" card.
enum TodaySummary {
    static func copies(in items: [ClipboardItem], now: Date, calendar: Calendar = .current) -> Int {
        items.filter { calendar.isDate($0.date, inSameDayAs: now) }.count
    }
}
