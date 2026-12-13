import CoreGraphics

/// Cards shown on the Island tab.
enum IslandWidgetKind: String, CaseIterable, Identifiable {
    case battery, worldClock, today, audioOutput, system, nextMeeting

    var id: String { rawValue }

    /// One long row, left to right.
    static let rows: [[IslandWidgetKind]] = [
        [.battery, .worldClock, .nextMeeting, .system, .audioOutput, .today],
    ]
    static let spacing: CGFloat = 8
    static let cardHeight: CGFloat = 130

    var cardWidth: CGFloat {
        switch self {
        case .battery, .audioOutput: return 165
        case .worldClock: return 220
        case .today, .system: return 150
        case .nextMeeting: return 175
        }
    }
}
