import Foundation

/// User preferences, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    private enum Key {
        static let enabledTabs = "enabledTabs"
        static let openOnHover = "openOnHover"
        static let eyesEnabled = "eyesEnabled"
        static let focusMinutes = "focusMinutes"
        static let breakMinutes = "breakMinutes"
        static let worldClocks = "worldClocks"
        static let captureAnimationsEnabled = "captureAnimationsEnabled"
        static let hudEnabled = "hudEnabled"
        static let screenshotsToTray = "screenshotsToTray"
        static let timerSound = "timerSound"
    }

    private let defaults: UserDefaults

    @Published var enabledTabs: [DockTab] { didSet { defaults.set(enabledTabs.map(\.rawValue), forKey: Key.enabledTabs) } }
    @Published var openOnHover: Bool { didSet { defaults.set(openOnHover, forKey: Key.openOnHover) } }
    @Published var eyesEnabled: Bool { didSet { defaults.set(eyesEnabled, forKey: Key.eyesEnabled) } }
    @Published var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Key.focusMinutes) } }
    @Published var breakMinutes: Int { didSet { defaults.set(breakMinutes, forKey: Key.breakMinutes) } }
    @Published var worldClocks: [String] { didSet { defaults.set(worldClocks, forKey: Key.worldClocks) } }
    @Published var captureAnimationsEnabled: Bool { didSet { defaults.set(captureAnimationsEnabled, forKey: Key.captureAnimationsEnabled) } }
    @Published var hudEnabled: Bool { didSet { defaults.set(hudEnabled, forKey: Key.hudEnabled) } }
    @Published var screenshotsToTray: Bool { didSet { defaults.set(screenshotsToTray, forKey: Key.screenshotsToTray) } }
    @Published var timerSound: Bool { didSet { defaults.set(timerSound, forKey: Key.timerSound) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.stringArray(forKey: Key.enabledTabs) {
            enabledTabs = DockTab.decodeKnown(raw)
        } else {
            enabledTabs = DockTab.allCases
        }
        openOnHover = defaults.object(forKey: Key.openOnHover) as? Bool ?? true
        eyesEnabled = defaults.object(forKey: Key.eyesEnabled) as? Bool ?? true
        focusMinutes = Self.clampedMinutes(defaults.object(forKey: Key.focusMinutes) as? Int, fallback: 25)
        breakMinutes = Self.clampedMinutes(defaults.object(forKey: Key.breakMinutes) as? Int, fallback: 5)
        worldClocks = defaults.stringArray(forKey: Key.worldClocks) ?? ["Asia/Ho_Chi_Minh", "Australia/Sydney", "America/New_York"]
        captureAnimationsEnabled = defaults.object(forKey: Key.captureAnimationsEnabled) as? Bool ?? true
        hudEnabled = defaults.object(forKey: Key.hudEnabled) as? Bool ?? true
        screenshotsToTray = defaults.object(forKey: Key.screenshotsToTray) as? Bool ?? true
        timerSound = defaults.object(forKey: Key.timerSound) as? Bool ?? true
    }

    static func clampedMinutes(_ value: Int?, fallback: Int) -> Int {
        guard let value, (1...180).contains(value) else { return fallback }
        return value
    }
}
