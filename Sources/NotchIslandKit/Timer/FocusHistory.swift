import Foundation

/// Focus minutes and sessions on one local day ("2026-12-15").
struct FocusDay: Codable, Equatable {
    let day: String
    var sessions: Int
    var minutes: Int
}

/// One bar of the week chart.
struct FocusBar: Equatable, Identifiable {
    let day: String
    /// One-letter weekday ("T").
    let label: String
    let minutes: Int
    let isToday: Bool

    var id: String { day }
}

/// Completed focus sessions per day, for the last `keptDays` days.
struct FocusHistory: Codable, Equatable {
    /// Sorted by day; day keys sort like dates.
    private(set) var days: [FocusDay] = []

    static let keptDays = 30

    /// Counts a focus session that ran its full length, ending at `date`.
    mutating func record(minutes: Int, at date: Date, calendar: Calendar) {
        guard minutes > 0 else { return }
        let key = Self.key(for: date, calendar: calendar)
        if let index = days.firstIndex(where: { $0.day == key }) {
            days[index].sessions += 1
            days[index].minutes += minutes
        } else {
            days.append(FocusDay(day: key, sessions: 1, minutes: minutes))
            days.sort { $0.day < $1.day }
        }
        if let cutoff = calendar.date(byAdding: .day, value: -(Self.keptDays - 1), to: date) {
            let oldest = Self.key(for: cutoff, calendar: calendar)
            days.removeAll { $0.day < oldest }
        }
    }

    func day(of date: Date, calendar: Calendar) -> FocusDay {
        let key = Self.key(for: date, calendar: calendar)
        return days.first { $0.day == key } ?? FocusDay(day: key, sessions: 0, minutes: 0)
    }

    /// Seven bars, oldest first, the last one being `date`'s day.
    func lastWeek(endingOn date: Date, calendar: Calendar) -> [FocusBar] {
        (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: date) else { return nil }
            let weekday = calendar.component(.weekday, from: day)
            return FocusBar(
                day: Self.key(for: day, calendar: calendar),
                label: calendar.veryShortWeekdaySymbols[weekday - 1],
                minutes: self.day(of: day, calendar: calendar).minutes,
                isToday: offset == 0
            )
        }
    }

    static func summary(_ day: FocusDay) -> String {
        guard day.sessions > 0 else { return "No focus sessions yet today" }
        let sessions = day.sessions == 1 ? "1 session" : String(day.sessions) + " sessions"
        return "Today: " + String(day.minutes) + " min · " + sessions
    }

    private static func key(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0, month = parts.month ?? 0, day = parts.day ?? 0
        return String(year) + "-" + (month < 10 ? "0" : "") + String(month) + "-" + (day < 10 ? "0" : "") + String(day)
    }
}

/// `focus-history.json` in Application Support. A missing or damaged file means no history.
struct FocusHistoryStore {
    let file: URL

    static let standard = FocusHistoryStore(file: SupportDirectory.root.appendingPathComponent("focus-history.json"))

    func load() -> FocusHistory {
        guard let data = try? Data(contentsOf: file),
              let history = try? JSONDecoder().decode(FocusHistory.self, from: data) else { return FocusHistory() }
        return history
    }

    /// Returns false if the file couldn't be written.
    @discardableResult
    func save(_ history: FocusHistory) -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(history).write(to: file, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
