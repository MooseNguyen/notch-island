import AppKit
import Combine

/// Tells on the closed notch when a long command in a terminal ends. It looks for new commands
/// every 10 s, and the kernel reports the end of each one. `ps`, the costly part, runs only when
/// something new has been in the foreground for a while.
final class CommandWatchService {
    static let interval: TimeInterval = 10
    /// Younger commands wait for a later look, so short ones never cost a `ps`. Together with
    /// `interval` it stays under `CommandWatch.minimumDuration`.
    static let settlingSeconds: TimeInterval = 10

    private let settings: AppSettings
    private let activities: LiveActivityCenter
    private let screen: ScreenActivity
    private let foreground: () -> Set<Int32>
    private let readJobs: () -> [TerminalJob]?
    private let isOutOfSight: (TerminalHost) -> Bool
    private let queue = DispatchQueue(label: "dev.notchisland.commands", qos: .utility)
    private var watch = CommandWatch()
    private var exits: [Int32: DispatchSourceProcess] = [:]
    private var timer: Timer?
    private var inFlight = false
    /// Foreground processes of the last look, each already read with `ps`.
    private var seen: Set<Int32> = []
    private var settingObserver: AnyCancellable?
    /// How many commands the notice on screen stands for, and until when.
    private var notice = (count: 0, until: Date.distantPast)

    /// - Parameters:
    ///   - foreground: the processes in the foreground of a terminal. Called off the main thread.
    ///   - readJobs: the commands running now, or nil if they couldn't be read. Called off the main thread.
    ///   - isOutOfSight: whether the terminal app is open but not in front.
    init(
        settings: AppSettings, activities: LiveActivityCenter, screen: ScreenActivity,
        foreground: @escaping () -> Set<Int32> = { ForegroundProcesses.leaders(olderThan: settlingSeconds) },
        readJobs: @escaping () -> [TerminalJob]? = TerminalJobs.read,
        isOutOfSight: @escaping (TerminalHost) -> Bool = { $0.isOutOfSight }
    ) {
        self.settings = settings
        self.activities = activities
        self.screen = screen
        self.foreground = foreground
        self.readJobs = readJobs
        self.isOutOfSight = isOutOfSight
    }

    deinit {
        timer?.invalidate()
        exits.values.forEach { $0.cancel() }
    }

    func start() {
        screen.onChange { [weak self] _ in self?.update() }
        settingObserver = settings.$commandAlerts.dropFirst().sink { [weak self] _ in
            // The setting changes after this runs.
            DispatchQueue.main.async { self?.update() }
        }
        update()
    }

    private func update() {
        if !settings.commandAlerts { forgetAll() }
        guard settings.commandAlerts, screen.isActive else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in self?.look() }
        timer?.tolerance = 2
        look()
    }

    private func forgetAll() {
        exits.values.forEach { $0.cancel() }
        exits = [:]
        watch = CommandWatch()
        seen = []
        activities.clear(kindOf: .commandDone(program: "", duration: 0))
    }

    private func look() {
        guard !inFlight else { return }
        inFlight = true
        queue.async { [weak self, foreground, readJobs, seen] in
            let current = foreground()
            let jobs = current.isSubset(of: seen) ? [] : readJobs()
            DispatchQueue.main.async { self?.apply(jobs, foreground: current) }
        }
    }

    /// - Parameter jobs: nil when reading failed; the next look tries again.
    private func apply(_ jobs: [TerminalJob]?, foreground: Set<Int32>) {
        inFlight = false
        // Switched off during the look.
        guard settings.commandAlerts, let jobs else { return }
        seen = foreground
        for pid in watch.follow(jobs, now: Date()) {
            // Also reports a process that ended since the look.
            let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
            source.setEventHandler { [weak self] in self?.ended(pid) }
            source.resume()
            exits[pid] = source
        }
    }

    private func ended(_ pid: Int32) {
        exits.removeValue(forKey: pid)?.cancel()
        let now = Date()
        guard let command = watch.finished(pid, now: now), screen.isActive, isOutOfSight(command.host) else { return }
        notice = (count: now < notice.until ? notice.count + 1 : 1, until: now.addingTimeInterval(CommandWatch.noticeSeconds))
        activities.post(
            .commandDone(program: command.program, duration: command.duration, count: notice.count),
            duration: CommandWatch.noticeSeconds
        )
    }
}

extension TerminalJobs {
    /// The commands running now, without their folders. Blocking: call it off the main thread.
    static func read() -> [TerminalJob]? {
        CommandRunner.run(command).map { parse($0, currentUser: getuid()) }
    }
}

extension TerminalHost {
    /// False when the app is in front, or was quit (which ends every command in it).
    var isOutOfSight: Bool {
        NSWorkspace.shared.runningApplications.contains {
            !$0.isActive && !$0.isTerminated && matches(bundlePath: $0.bundleURL?.path, bundleID: $0.bundleIdentifier)
        }
    }
}
