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

    /// `enabled` with `tab` switched on or off, in canonical order. The last tab stays on,
    /// so the open notch always has something to show.
    static func toggling(_ tab: DockTab, in enabled: [DockTab]) -> [DockTab] {
        if enabled.contains(tab) {
            return enabled.count > 1 ? enabled.filter { $0 != tab } : enabled
        }
        let wanted = Set(enabled + [tab])
        return allCases.filter(wanted.contains)
    }
}
