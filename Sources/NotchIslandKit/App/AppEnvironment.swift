import AppKit
import Carbon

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
    let microphone: MicrophoneService
    let airDrop: AirDropSender
    let nowPlaying: NowPlayingService
    /// False when another app already owns the toggle shortcut.
    var hotKeyAvailable = true
    /// False when another app already owns ⌃⌥M.
    private(set) var micHotKeyAvailable = true
    private var micHotKey: HotKey?
    private var quitObserver: NSObjectProtocol?
    private lazy var settingsWindow = SettingsWindowController(
        settings: settings,
        hotKeyAvailable: { [unowned self] in self.hotKeyAvailable },
        micHotKeyAvailable: { [unowned self] in self.micHotKeyAvailable }
    )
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
        microphone = MicrophoneService(activities: activities)
    }

    func startServices() {
        power.start()
        hud.start()
        clipboard.start()
        calendar.start()
        audioOutput.start()
        nowPlaying.start()
        microphone.start()
        micHotKey = HotKey(keyCode: kVK_ANSI_M, modifiers: controlKey | optionKey) { [weak self] in
            self?.microphone.toggle()
        }
        micHotKeyAvailable = micHotKey != nil
        quitObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.microphone.restoreOnQuit()
        }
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
