import Foundation

/// An event typed as one English sentence ("Lunch tomorrow 12:30"), ready to add.
struct QuickEventDraft: Equatable {
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool

    /// "Lunch · Wed 16 Dec, 12:30–13:30", "Dentist · Fri 18 Dec, all day".
    func preview(calendar: Calendar = .current, locale: Locale = .current) -> String {
        let day = Self.formatter("EEEdMMM", calendar: calendar, locale: locale)
        let time = Self.formatter("jjmm", calendar: calendar, locale: locale)
        let when: String
        if isAllDay {
            when = day.string(from: start) + ", all day"
        } else if calendar.isDate(start, inSameDayAs: end) {
            when = day.string(from: start) + ", " + time.string(from: start) + "–" + time.string(from: end)
        } else {
            when = day.string(from: start) + ", " + time.string(from: start) + " – " + day.string(from: end) + ", " + time.string(from: end)
        }
        return title + " · " + when
    }

    private static func formatter(_ template: String, calendar: Calendar, locale: Locale) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }
}

/// Reads a date and time out of an English sentence with Apple's NSDataDetector; what is left
/// becomes the title. Relative words ("tomorrow", "Friday") are read against the current date.
enum QuickEvent {
    static let maxLength = 280
    static let defaultDuration: TimeInterval = 60 * 60
    static let untitled = "New event"

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
    /// Words that only tie the title to the time ("at 9am", "on Friday").
    private static let connectors: Set<String> = ["at", "on", "from", "by", "for", "in", "@"]
    private static let timePattern = try? NSRegularExpression(
        pattern: #"\d{1,2}(:\d{2})?\s*(am|pm)\b|\d{1,2}:\d{2}|\b(at|@)\s*\d{1,2}\b|\b(noon|midnight|tonight|morning|afternoon|evening)\b"#,
        options: [.caseInsensitive]
    )

    /// nil when no date is found, the text is empty, or it is longer than `maxLength`.
    static func parse(_ text: String, calendar: Calendar = .current) -> QuickEventDraft? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= maxLength,
              let match = firstDate(in: text, within: text.startIndex..<text.endIndex),
              let date = match.date else { return nil }
        let span = narrowed(match, in: text)
        let isAllDay = !mentionsTime(String(text[span]))
        let start = isAllDay ? calendar.startOfDay(for: date) : date
        let end = isAllDay
            ? calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
            : start.addingTimeInterval(match.duration > 0 ? match.duration : defaultDuration)
        let title = cleanTitle(String(text[..<span.lowerBound]) + " " + String(text[span.upperBound...]))
        return QuickEventDraft(title: title.isEmpty ? untitled : title, start: start, end: end, isAllDay: isAllDay)
    }

    private static func firstDate(in text: String, within range: Range<String.Index>) -> NSTextCheckingResult? {
        detector?.firstMatch(in: text, range: NSRange(range, in: text))
    }

    /// The detector sometimes counts words before the date as part of it ("Lunch tomorrow
    /// 12:30"). Drop words from the left while the same date and length are still read.
    private static func narrowed(_ match: NSTextCheckingResult, in text: String) -> Range<String.Index> {
        guard var span = Range(match.range, in: text) else { return text.startIndex..<text.startIndex }
        while let space = text[span].firstIndex(where: \.isWhitespace),
              let next = text[space..<span.upperBound].firstIndex(where: { !$0.isWhitespace }),
              let shorter = firstDate(in: text, within: next..<span.upperBound),
              shorter.date == match.date, shorter.duration == match.duration,
              let shorterRange = Range(shorter.range, in: text), shorterRange.upperBound == span.upperBound {
            span = shorterRange
        }
        return span
    }

    private static func mentionsTime(_ text: String) -> Bool {
        timePattern?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func cleanTitle(_ text: String) -> String {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let trim = CharacterSet(charactersIn: ",-–—:;")
        func isFiller(_ word: String) -> Bool {
            connectors.contains(word.lowercased()) || word.trimmingCharacters(in: trim).isEmpty
        }
        while let last = words.last, isFiller(last) { words.removeLast() }
        while let first = words.first, isFiller(first) { words.removeFirst() }
        return words.joined(separator: " ").trimmingCharacters(in: trim.union(.whitespaces))
    }
}
