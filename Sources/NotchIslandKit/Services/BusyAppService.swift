import Combine
import Foundation

/// Tells on the closed notch which app keeps the processor busy. One look a minute takes about
/// 2 ms, so it stays on the main thread; nothing is measured while the screens are off or locked.
final class BusyAppService {
    static let interval: TimeInterval = 60
    /// Processes below this many cores aren't worth looking up the app for.
    private static let smallestShare = 0.01

    private let settings: AppSettings
    private let activities: LiveActivityCenter
    private let screen: ScreenActivity
    private let onBattery: () -> Bool
    private let readTimes: () -> [Int32: TimeInterval]
    private let executable: (Int32) -> String?
    private let uptime: () -> TimeInterval
    private var watch = BusyAppWatch()
    private var last: (times: [Int32: TimeInterval], at: TimeInterval)?
    private var timer: Timer?
    private var settingObserver: AnyCancellable?

    init(
        settings: AppSettings, activities: LiveActivityCenter, screen: ScreenActivity, onBattery: @escaping () -> Bool,
        readTimes: @escaping () -> [Int32: TimeInterval] = ProcessTimes.read,
        executable: @escaping (Int32) -> String? = ProcessTimes.executable,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.settings = settings
        self.activities = activities
        self.screen = screen
        self.onBattery = onBattery
        self.readTimes = readTimes
        self.executable = executable
        self.uptime = uptime
    }

    deinit {
        timer?.invalidate()
    }

    func start() {
        screen.onChange { [weak self] _ in self?.update() }
        settingObserver = settings.$busyAppAlerts.dropFirst().sink { [weak self] _ in
            // The setting changes after this runs.
            DispatchQueue.main.async { self?.update() }
        }
        update()
    }

    private func update() {
        guard settings.busyAppAlerts, screen.isActive else {
            timer?.invalidate()
            timer = nil
            last = nil
            watch.interrupt()
            return
        }
        guard timer == nil else { return }
        last = (readTimes(), uptime())
        let timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in self?.look() }
        timer.tolerance = Self.interval / 10
        self.timer = timer
    }

    /// Internal so tests don't wait for the timer.
    func look() {
        guard let last else { return }
        let times = readTimes(), now = uptime(), seconds = now - last.at
        self.last = (times, now)
        guard seconds > 0 else { return }
        var shares: [BusyApp: Double] = [:]
        for (pid, time) in times {
            // A number that now belongs to a later process has used less than before.
            guard let before = last.times[pid], time - before >= Self.smallestShare * seconds, let path = executable(pid) else { continue }
            shares[BusyApp(executable: path), default: 0] += (time - before) / seconds
        }
        if let alert = watch.look(shares, seconds: seconds, onBattery: onBattery(), now: now) {
            activities.post(.busyApp(alert), duration: BusyAppAlert.displaySeconds)
        }
    }
}
