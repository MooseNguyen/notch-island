import Testing
@testable import NotchIslandKit

/// What views rely on: they follow what they read, also through another object, and nothing else.
@MainActor
struct ObservationTests {
    @Test func aTimerTickLeavesTheOtherActivityViewsAlone() {
        let activities = LiveActivityCenter()
        let tick = { activities.post(.pomodoro(isFocus: true, remaining: 10)) }
        #expect(!isChange(in: { activities.edgeLight }, by: tick))
        #expect(!isChange(in: { activities.lastCapture }, by: tick))
        #expect(isChange(in: { activities.current }, by: { activities.post(.pomodoro(isFocus: true, remaining: 9)) }))
    }

    @Test func shortcutPinsFollowTheSettings() {
        let settings = AppSettings(defaults: freshDefaults())
        let shortcuts = ShortcutsService(settings: settings)
        #expect(isChange(in: { shortcuts.canPinMore }, by: { settings.pinnedShortcuts = ["a"] }))
    }

    @Test func newTimerLengthsReachTheTimer() async {
        let settings = AppSettings(defaults: freshDefaults())
        let pomodoro = PomodoroService(settings: settings, activities: LiveActivityCenter(), historyStore: FocusHistoryStore(file: makeTemporaryDirectory().appendingPathComponent("focus.json")))
        settings.focusMinutes = 40
        settings.breakMinutes = 7
        await mainQueueTurn()
        #expect(pomodoro.state.focusMinutes == 40)
        #expect(pomodoro.state.breakMinutes == 7)
    }

    @Test func everySwitchIsSaved() {
        let defaults = freshDefaults()
        let switches: [ReferenceWritableKeyPath<AppSettings, Bool>] = [
            \.openOnHover, \.eyesEnabled, \.captureAnimationsEnabled, \.hudEnabled, \.hidesSystemHUD, \.screenshotsToTray,
            \.timerSound, \.quietFocus, \.busyAppAlerts, \.batteryAlerts, \.showOnAllDisplays, \.checkForUpdates,
            \.ciWatchInBackground, \.agentsBesideEyes, \.agentSound, \.commandAlerts,
        ]
        let settings = AppSettings(defaults: defaults)
        let before = switches.map { settings[keyPath: $0] }
        for item in switches { settings[keyPath: item].toggle() }
        settings.batteryAlertPercent = 35
        settings.worldClocks = ["Asia/Tokyo"]
        settings.devFolders = ["/tmp/code"]
        settings.pinnedShortcuts = ["a"]
        let saved = AppSettings(defaults: defaults)
        #expect(switches.map { saved[keyPath: $0] } == before.map { !$0 })
        #expect(saved.batteryAlertPercent == 35)
        #expect(saved.worldClocks == ["Asia/Tokyo"])
        #expect(saved.devFolders == ["/tmp/code"])
        #expect(saved.pinnedShortcuts == ["a"])
    }
}
