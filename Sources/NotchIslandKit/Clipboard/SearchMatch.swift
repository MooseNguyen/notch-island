import SwiftUI

/// Shows why a card matches a search: the part of its text with the match, and the match marked.
enum SearchMatch {
    /// More than a card has room for; the rest is never laid out.
    static let length = 300
    /// A match this far into the first line is still in view.
    private static let visiblePrefix = 24
    private static let context = 12

    /// The start of `text`, or the part around the first match when that is further down.
    static func excerpt(of text: String, query: String) -> String {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, let match = text.range(of: query, options: .caseInsensitive, locale: .current) else {
            return String(text.prefix(length))
        }
        let before = text[..<match.lowerBound]
        guard before.contains(where: \.isNewline) || before.dropFirst(visiblePrefix).first != nil else { return String(text.prefix(length)) }
        // From the start of the match's own line if that is near, else from the start of a word.
        let lead = before.suffix(context)
        let gap = lead.lastIndex(where: \.isNewline) ?? lead.firstIndex(where: \.isWhitespace)
        let start = gap.map { text.index(after: $0) } ?? lead.startIndex
        return "…" + text[start...].prefix(length)
    }

    /// `text` with every match of `query` marked.
    static func highlighted(_ text: String, query: String) -> AttributedString {
        var result = AttributedString(text)
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return result }
        var rest = text.startIndex..<text.endIndex
        while let match = text.range(of: query, options: .caseInsensitive, range: rest, locale: .current), !match.isEmpty {
            if let marked = Range(match, in: result) {
                result[marked].backgroundColor = .yellow
                result[marked].foregroundColor = .black
            }
            rest = match.upperBound..<text.endIndex
        }
        return result
    }
}
