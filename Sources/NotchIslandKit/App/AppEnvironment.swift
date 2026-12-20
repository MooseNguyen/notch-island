import AppKit
import Carbon
import Combine

/// Owns every long-lived service and wires them together. Created once at launch.
final class AppEnvironment {
    let settings: AppSettings
    let activities = LiveActivityCenter()
    let screen = ScreenActivity()
    let power: PowerService
    let hud: HUDService
    let mediaKeys: MediaKeyInterceptor
    let clipboard: ClipboardService
    let tray = TrayStore()
    let pomodoro: PomodoroService
    let calendar: CalendarService
    let systemStats = SystemStats()
    let audioOutput = AudioOutputService()
    let keepAwake = KeepAwake()
    let toolDrafts = ToolDrafts()
    let quickNotes: QuickNoteService
    let snippets = SnippetStore()
    let clipboardTab = ClipboardTabState()
    let dev: DevService
    let ci: CIService
    let agents: AgentService
    private let commands: CommandWatchService
    let bluetooth = BluetoothService()
    let camera = CameraService()
    let weather = WeatherService()
    let shortcuts: ShortcutsService
    let microphone: MicrophoneService
    let airDrop: AirDropSender
    let nowPlaying: NowPlayingService
    let updates: UpdateService
    let deviceUse: DeviceUseService
    /// False when another app already owns the toggle shortcut.
    var hotKeyAvailable = true
    /// False when another app already owns ⌃⌥M.
    private(set) var micHotKeyAvailable = true
    private var micHotKey: HotKey?
    /// False when another app already owns ⌃⌥V.
    private(set) var plainTextHotKeyAvailable = true
    private var plainTextHotKey: HotKey?
    private var quitObserver: NSObjectProtocol?
    private var cameraObserver: AnyCancellable?
    private lazy var settingsWindow = SettingsWindowController(
        settings: settings,
        updates: updates,
        mediaKeys: mediaKeys,
        hotKeyAvailable: { [unowned self] in self.hotKeyAvailable },
        micHotKeyAvailable: { [unowned self] in self.micHotKeyAvailable },
        plainTextHotKeyAvailable: { [unowned self] in self.plainTextHotKeyAvailable }
    )
    private let screenshots = ScreenshotWatcher()
    private let downloads: DownloadWatcher
    private var batteryAlerts: BatteryAlertService?
    private let busyApps: BusyAppService

    init(settings: AppSettings = AppSettings()) {
        self.settings = settings
        quickNotes = QuickNoteService(drafts: toolDrafts)
        power = PowerService(activities: activities)
        let power = power
        // A Mac without a battery is always plugged in.
        busyApps = BusyAppService(settings: settings, activities: activities, screen: screen, onBattery: { power.snapshot?.onAC == false })
        hud = HUDService(settings: settings, screen: screen)
        mediaKeys = MediaKeyInterceptor(handle: hud.handle)
        clipboard = ClipboardService(activities: activities, settings: settings, screen: screen)
        pomodoro = PomodoroService(settings: settings, activities: activities)
        calendar = CalendarService(activities: activities)
        downloads = DownloadWatcher(activities: activities)
        dev = DevService(settings: settings)
        ci = CIService(settings: settings, activities: activities, screen: screen)
        agents = AgentService(settings: settings, activities: activities)
        commands = CommandWatchService(settings: settings, activities: activities, screen: screen)
        airDrop = AirDropSender(activities: activities)
        nowPlaying = NowPlayingService(activities: activities)
        shortcuts = ShortcutsService(settings: settings)
        microphone = MicrophoneService(activities: activities)
        updates = UpdateService(settings: settings, activities: activities)
        let camera = camera
        deviceUse = DeviceUseService(activities: activities, ownCameraActive: { camera.isCapturing })
    }

    func startServices() {
        screen.start()
        power.start()
        hud.start()
        mediaKeys.start(settings: settings)
        clipboard.start()
        calendar.start()
        audioOutput.start()
        nowPlaying.start()
        ci.start()
        agents.start()
        commands.start()
        microphone.start()
        micHotKey = HotKey(keyCode: kVK_ANSI_M, modifiers: controlKey | optionKey) { [weak self] in
            self?.microphone.toggle()
        }
        micHotKeyAvailable = micHotKey != nil
        plainTextHotKey = HotKey(keyCode: kVK_ANSI_V, modifiers: controlKey | optionKey) { [weak self] in
            self?.clipboard.stripFormatting()
        }
        plainTextHotKeyAvailable = plainTextHotKey != nil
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
        updates.start()
        deviceUse.start()
        cameraObserver = camera.$isCapturing.removeDuplicates().sink { [weak self] _ in self?.deviceUse.scheduleRefresh() }
        busyApps.start()
        batteryAlerts = BatteryAlertService(power: power, bluetooth: bluetooth, settings: settings, activities: activities)
    }

    func openSettings() {
        settingsWindow.show()
    }
}
