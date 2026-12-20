import Foundation

/// User preferences, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    private enum Key {
        static let enabledTabs = "enabledTabs"
        static let tabOrder = "tabOrder"
        static let openOnHover = "openOnHover"
        static let eyesEnabled = "eyesEnabled"
        static let focusMinutes = "focusMinutes"
        static let breakMinutes = "breakMinutes"
        static let worldClocks = "worldClocks"
        static let captureAnimationsEnabled = "captureAnimationsEnabled"
        static let hudEnabled = "hudEnabled"
        static let hidesSystemHUD = "hidesSystemHUD"
        static let screenshotsToTray = "screenshotsToTray"
        static let timerSound = "timerSound"
        static let quietFocus = "quietFocus"
        static let batteryAlerts = "batteryAlerts"
        static let busyAppAlerts = "busyAppAlerts"
        static let batteryAlertPercent = "batteryAlertPercent"
        static let knownTabs = "knownTabs"
        static let devFolders = "devFolders"
        /// The single folder saved before several were allowed.
        static let legacyDevFolder = "devFolder"
        static let showOnAllDisplays = "showOnAllDisplays"
        static let pinnedShortcuts = "pinnedShortcuts"
        static let checkForUpdates = "checkForUpdates"
        static let ciWatchInBackground = "ciWatchInBackground"
        static let agentsBesideEyes = "agentsBesideEyes"
        static let agentSound = "agentSound"
        static let commandAlerts = "commandAlerts"
    }

    private let defaults: UserDefaults

    @Published var enabledTabs: [DockTab] { didSet { defaults.set(enabledTabs.map(\.rawValue), forKey: Key.enabledTabs) } }
    /// Every tab in the user's order, so a tab that is switched off keeps its place.
    @Published var tabOrder: [DockTab] {
        didSet {
            defaults.set(tabOrder.map(\.rawValue), forKey: Key.tabOrder)
            enabledTabs = tabOrder.filter(enabledTabs.contains)
        }
    }
    @Published var openOnHover: Bool { didSet { defaults.set(openOnHover, forKey: Key.openOnHover) } }
    @Published var eyesEnabled: Bool { didSet { defaults.set(eyesEnabled, forKey: Key.eyesEnabled) } }
    @Published var focusMinutes: Int { didSet { defaults.set(focusMinutes, forKey: Key.focusMinutes) } }
    @Published var breakMinutes: Int { didSet { defaults.set(breakMinutes, forKey: Key.breakMinutes) } }
    @Published var worldClocks: [String] { didSet { defaults.set(worldClocks, forKey: Key.worldClocks) } }
    @Published var captureAnimationsEnabled: Bool { didSet { defaults.set(captureAnimationsEnabled, forKey: Key.captureAnimationsEnabled) } }
    @Published var hudEnabled: Bool { didSet { defaults.set(hudEnabled, forKey: Key.hudEnabled) } }
    /// Handle the volume and brightness keys ourselves, so macOS shows no overlay. Needs Accessibility.
    @Published var hidesSystemHUD: Bool { didSet { defaults.set(hidesSystemHUD, forKey: Key.hidesSystemHUD) } }
    @Published var screenshotsToTray: Bool { didSet { defaults.set(screenshotsToTray, forKey: Key.screenshotsToTray) } }
    @Published var timerSound: Bool { didSet { defaults.set(timerSound, forKey: Key.timerSound) } }
    /// Keep news that can wait until a focus phase is over.
    @Published var quietFocus: Bool { didSet { defaults.set(quietFocus, forKey: Key.quietFocus) } }
    /// Say when an app keeps the processor busy for minutes.
    @Published var busyAppAlerts: Bool { didSet { defaults.set(busyAppAlerts, forKey: Key.busyAppAlerts) } }
    @Published var batteryAlerts: Bool { didSet { defaults.set(batteryAlerts, forKey: Key.batteryAlerts) } }
    /// Low-battery warning level for the Mac and Bluetooth devices; the Mac also warns at 10 %.
    @Published var batteryAlertPercent: Int { didSet { defaults.set(batteryAlertPercent, forKey: Key.batteryAlertPercent) } }
    /// The folders the Dev tab scans for git repositories; never empty.
    @Published var devFolders: [String] { didSet { defaults.set(devFolders, forKey: Key.devFolders) } }
    /// A notch on every display, or only on the notched (else primary) one.
    @Published var showOnAllDisplays: Bool { didSet { defaults.set(showOnAllDisplays, forKey: Key.showOnAllDisplays) } }
    /// Identifiers of the shortcuts pinned in the Tools tab (at most `ShortcutPins.limit`).
    @Published var pinnedShortcuts: [String] { didSet { defaults.set(pinnedShortcuts, forKey: Key.pinnedShortcuts) } }
    /// Release builds look for a newer version on GitHub once a day.
    @Published var checkForUpdates: Bool { didSet { defaults.set(checkForUpdates, forKey: Key.checkForUpdates) } }
    /// Watch GitHub Actions runs while no CI card is open, for the closed notch and failure alerts.
    @Published var ciWatchInBackground: Bool { didSet { defaults.set(ciWatchInBackground, forKey: Key.ciWatchInBackground) } }
    /// Show running Claude Code sessions beside the eyes of the closed notch.
    @Published var agentsBesideEyes: Bool { didSet { defaults.set(agentsBesideEyes, forKey: Key.agentsBesideEyes) } }
    /// Play a sound when a Claude Code session needs an answer.
    @Published var agentSound: Bool { didSet { defaults.set(agentSound, forKey: Key.agentSound) } }
    /// Say when a long terminal command ends.
    @Published var commandAlerts: Bool { didSet { defaults.set(commandAlerts, forKey: Key.commandAlerts) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let order = DockTab.completeOrder(DockTab.decodeKnown(defaults.stringArray(forKey: Key.tabOrder) ?? []))
        tabOrder = order
        if let raw = defaults.stringArray(forKey: Key.enabledTabs) {
            // Tabs added since the list was saved show up once; after that the user decides.
            let known = defaults.stringArray(forKey: Key.knownTabs).map(DockTab.decodeKnown) ?? DockTab.legacyTabs
            let wanted = Set(DockTab.decodeKnown(raw) + DockTab.allCases.filter { !known.contains($0) })
            let tabs = order.filter(wanted.contains)
            enabledTabs = tabs
            // They are known from now on, so without saving them they would be gone next launch.
            defaults.set(tabs.map(\.rawValue), forKey: Key.enabledTabs)
        } else {
            enabledTabs = order
        }
        defaults.set(DockTab.allCases.map(\.rawValue), forKey: Key.knownTabs)
        openOnHover = defaults.object(forKey: Key.openOnHover) as? Bool ?? true
        eyesEnabled = defaults.object(forKey: Key.eyesEnabled) as? Bool ?? true
        focusMinutes = Self.clampedMinutes(defaults.object(forKey: Key.focusMinutes) as? Int, fallback: 25)
        breakMinutes = Self.clampedMinutes(defaults.object(forKey: Key.breakMinutes) as? Int, fallback: 5)
        worldClocks = defaults.stringArray(forKey: Key.worldClocks) ?? ["Asia/Ho_Chi_Minh", "Australia/Sydney", "America/New_York"]
        captureAnimationsEnabled = defaults.object(forKey: Key.captureAnimationsEnabled) as? Bool ?? true
        hudEnabled = defaults.object(forKey: Key.hudEnabled) as? Bool ?? true
        hidesSystemHUD = defaults.object(forKey: Key.hidesSystemHUD) as? Bool ?? false
        screenshotsToTray = defaults.object(forKey: Key.screenshotsToTray) as? Bool ?? true
        timerSound = defaults.object(forKey: Key.timerSound) as? Bool ?? true
        quietFocus = defaults.object(forKey: Key.quietFocus) as? Bool ?? true
        busyAppAlerts = defaults.object(forKey: Key.busyAppAlerts) as? Bool ?? true
        batteryAlerts = defaults.object(forKey: Key.batteryAlerts) as? Bool ?? true
        checkForUpdates = defaults.object(forKey: Key.checkForUpdates) as? Bool ?? true
        ciWatchInBackground = defaults.object(forKey: Key.ciWatchInBackground) as? Bool ?? true
        agentsBesideEyes = defaults.object(forKey: Key.agentsBesideEyes) as? Bool ?? true
        agentSound = defaults.object(forKey: Key.agentSound) as? Bool ?? true
        commandAlerts = defaults.object(forKey: Key.commandAlerts) as? Bool ?? true
        batteryAlertPercent = min(50, max(10, defaults.object(forKey: Key.batteryAlertPercent) as? Int ?? 20))
        devFolders = defaults.stringArray(forKey: Key.devFolders).flatMap { $0.isEmpty ? nil : $0 }
            ?? defaults.string(forKey: Key.legacyDevFolder).map { [$0] }
            ?? [NSHomeDirectory() + "/Dev"]
        showOnAllDisplays = defaults.object(forKey: Key.showOnAllDisplays) as? Bool ?? true
        pinnedShortcuts = Array((defaults.stringArray(forKey: Key.pinnedShortcuts) ?? []).prefix(ShortcutPins.limit))
    }

    static func clampedMinutes(_ value: Int?, fallback: Int) -> Int {
        guard let value, (1...180).contains(value) else { return fallback }
        return value
    }
}
