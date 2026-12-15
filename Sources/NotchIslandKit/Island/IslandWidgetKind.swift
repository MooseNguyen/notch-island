import CoreGraphics

/// Cards shown on the Island tab.
enum IslandWidgetKind: String, CaseIterable, Identifiable {
    case battery, worldClock, nextMeeting, mirror, today, dev, system, audioOutput

    var id: String { rawValue }

    /// Five small cards on top; the wide Dev card and two cards below. Both rows fill the
    /// 1000 pt Island tab inside its 14 pt side padding (972 pt).
    static let rows: [[IslandWidgetKind]] = [
        [.battery, .worldClock, .nextMeeting, .mirror, .today],
        [.dev, .system, .audioOutput],
    ]
    static let spacing: CGFloat = 8
    static let cardHeight: CGFloat = 141
    /// Listening ports listed on the Dev card.
    static let devCardPortLimit = 4

    var cardWidth: CGFloat {
        switch self {
        case .battery, .worldClock, .nextMeeting, .mirror, .today: return 188
        case .system, .audioOutput: return 237
        case .dev: return 482
        }
    }
}
