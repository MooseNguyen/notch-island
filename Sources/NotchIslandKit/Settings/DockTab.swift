import Foundation

/// A tab of the open notch dashboard.
enum DockTab: String, CaseIterable, Codable, Identifiable {
    case island, clipboard, tray, music, dev, agents, timer, calendar, tools

    /// The tabs that existed before tabs were tracked as "known"; anything else is new to users
    /// who saved their tab list before it was added.
    static let legacyTabs: [DockTab] = [.island, .clipboard, .tray, .timer, .calendar, .tools]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .island: return "Island"
        case .clipboard: return "Clipboard"
        case .tray: return "Tray"
        case .timer: return "Timer"
        case .calendar: return "Calendar"
        case .tools: return "Tools"
        case .dev: return "Dev"
        case .agents: return "Agents"
        case .music: return "Music"
        }
    }

    var symbol: String {
        switch self {
        case .island: return "square.grid.2x2"
        case .clipboard: return "doc.on.clipboard"
        case .tray: return "tray"
        case .timer: return "timer"
        case .calendar: return "calendar"
        case .tools: return "wrench.and.screwdriver"
        case .dev: return "chevron.left.forwardslash.chevron.right"
        case .agents: return AgentsRunningIcon.symbol
        case .music: return "music.note"
        }
    }

    /// Tall tabs get the taller body height.
    var isTall: Bool { self == .calendar }

    /// The tab `step` positions away from `current` within `tabs`, wrapping around.
    static func cycle(from current: DockTab, by step: Int, within tabs: [DockTab]) -> DockTab {
        guard !tabs.isEmpty else { return current }
        guard let index = tabs.firstIndex(of: current) else { return tabs[0] }
        let count = tabs.count
        return tabs[((index + step) % count + count) % count]
    }

    /// Decodes stored raw values, dropping ones that no longer exist so a
    /// removed case never resets the user's saved tabs.
    static func decodeKnown(_ raw: [String]) -> [DockTab] {
        raw.compactMap(DockTab.init(rawValue:))
    }

    /// `saved` as an order of every tab: duplicates are dropped, and a tab missing from it goes
    /// right after the one that precedes it by default.
    static func completeOrder(_ saved: [DockTab]) -> [DockTab] {
        var order: [DockTab] = []
        for tab in saved where !order.contains(tab) { order.append(tab) }
        var previous: DockTab?
        for tab in allCases {
            if !order.contains(tab) {
                let index = previous.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
                order.insert(tab, at: index)
            }
            previous = tab
        }
        return order
    }

    /// `order` with `tab` moved `step` positions; unchanged if that would leave the list.
    static func moving(_ tab: DockTab, by step: Int, in order: [DockTab]) -> [DockTab] {
        guard let index = order.firstIndex(of: tab), order.indices.contains(index + step) else { return order }
        var moved = order
        moved.remove(at: index)
        moved.insert(tab, at: index + step)
        return moved
    }

    /// `enabled` with `tab` switched on or off, following `order`. The last tab stays on,
    /// so the open notch always has something to show.
    static func toggling(_ tab: DockTab, in enabled: [DockTab], order: [DockTab]) -> [DockTab] {
        if enabled.contains(tab) {
            return enabled.count > 1 ? enabled.filter { $0 != tab } : enabled
        }
        let wanted = Set(enabled + [tab])
        return order.filter(wanted.contains)
    }

    /// The tab the notch opens on: the one used last, or the agents while the notch says that
    /// one of them needs an answer.
    static func toOpen(selected: DockTab, enabled: [DockTab], showing activity: LiveActivity?) -> DockTab {
        if case .agentsWaiting = activity, enabled.contains(.agents) { return .agents }
        return enabled.contains(selected) ? selected : enabled.first ?? selected
    }
}
