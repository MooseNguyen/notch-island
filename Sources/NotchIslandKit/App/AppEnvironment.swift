import AppKit

/// Owns every long-lived service and wires them together. Created once at launch.
final class AppEnvironment {
    let settings: AppSettings
    let activities = LiveActivityCenter()
    let power: PowerService
    let hud: HUDService
    let clipboard: ClipboardService
    let tray = TrayStore()
    let pomodoro: PomodoroService
    let calendar: CalendarService
    let systemStats = SystemStats()
    let audioOutput = AudioOutputService()
    let keepAwake = KeepAwake()
    let quickNotes = QuickNoteStore()
    let toolDrafts = ToolDrafts()
    let dev: DevService
    let bluetooth = BluetoothService()
    let camera = CameraService()
    let weather = WeatherService()
    let shortcuts: ShortcutsService
    let airDrop: AirDropSender
    let nowPlaying: NowPlayingService
    /// False when another app already owns the toggle shortcut.
    var hotKeyAvailable = true
    private lazy var settingsWindow = SettingsWindowController(settings: settings, hotKeyAvailable: { [unowned self] in self.hotKeyAvailable })
    private let screenshots = ScreenshotWatcher()
    private let downloads: DownloadWatcher
    private var batteryAlerts: BatteryAlertService?

    init(settings: AppSettings = AppSettings()) {
        self.settings = settings
        power = PowerService(activities: activities)
        hud = HUDService(settings: settings)
        clipboard = ClipboardService(activities: activities, settings: settings)
        pomodoro = PomodoroService(settings: settings, activities: activities)
        calendar = CalendarService(activities: activities)
        downloads = DownloadWatcher(activities: activities)
        dev = DevService(settings: settings)
        airDrop = AirDropSender(activities: activities)
        nowPlaying = NowPlayingService(activities: activities)
        shortcuts = ShortcutsService(settings: settings)
    }

    func startServices() {
        power.start()
        hud.start()
        clipboard.start()
        calendar.start()
        audioOutput.start()
        nowPlaying.start()
        screenshots.onScreenshot { [weak self] url in
            guard let self else { return }
            if self.settings.screenshotsToTray { self.tray.add([url]) }
            if self.settings.captureAnimationsEnabled {
                self.activities.post(.capture(.screenshot), duration: CaptureKind.screenshot.displaySeconds)
            }
        }
        screenshots.start()
        downloads.start()
        batteryAlerts = BatteryAlertService(power: power, bluetooth: bluetooth, settings: settings, activities: activities)
    }

    func openSettings() {
        settingsWindow.show()
    }
}
