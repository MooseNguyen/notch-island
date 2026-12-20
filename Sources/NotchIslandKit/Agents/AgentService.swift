import AppKit
import Combine
import Observation

/// Claude Code sessions on this Mac, read from the files Claude keeps. Nothing is polled:
/// FSEvents reports a changed session and the kernel reports one whose process ended. The
/// stored chats, which are large, are read only while the Agents tab is open.
@Observable
final class AgentService {
    /// Open sessions: waiting ones first, then running ones.
    private(set) var live: [AgentSession] = []
    private(set) var recent: [AgentSession] = []
    /// How many sessions the closed notch shows as running; 0 with the setting off.
    private(set) var runningCount = 0
    /// How many sessions the closed notch shows as waiting for the user; 0 with the setting off.
    private(set) var waitingCount = 0
    private(set) var hasLoaded = false
    private(set) var isUnreadable = false

    private let settings: AppSettings
    private let activities: LiveActivityCenter
    @ObservationIgnored private var watch = AgentWatch()
    private let sessionsFolder: URL
    private let reader: LiveSessionReader
    /// Touched only on `queue`.
    private let chats: StoredChatReader
    private let queue = DispatchQueue(label: "dev.notchisland.agents", qos: .utility)
    @ObservationIgnored private var viewers = ViewerCount()
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var exits: [Int32: DispatchSourceProcess] = [:]
    @ObservationIgnored private var inFlight = false
    @ObservationIgnored private var changedInFlight = false
    @ObservationIgnored private var settingObserver: AnyCancellable?
    /// The system sound played when a session starts waiting, and once more if it isn't answered.
    private static let waitingSound = "Ping"
    private let reminderDelay: TimeInterval
    private let playSound: () -> Void
    /// One per waiting session that hasn't been reminded of yet.
    @ObservationIgnored private var reminders: [String: DispatchWorkItem] = [:]

    init(settings: AppSettings, activities: LiveActivityCenter, home: URL = FileManager.default.homeDirectoryForCurrentUser,
         reminderDelay: TimeInterval = AgentWatch.reminderDelay, playSound: @escaping () -> Void = { NSSound(named: AgentService.waitingSound)?.play() }) {
        self.reminderDelay = reminderDelay
        self.playSound = playSound
        self.settings = settings
        self.activities = activities
        sessionsFolder = home.appendingPathComponent(".claude/sessions", isDirectory: true)
        reader = LiveSessionReader(folder: sessionsFolder)
        chats = StoredChatReader(folder: home.appendingPathComponent("Library/Application Support/Claude/claude-code-sessions", isDirectory: true))
    }

    deinit {
        exits.values.forEach { $0.cancel() }
        reminders.values.forEach { $0.cancel() }
    }

    func start() {
        settingObserver = settings.$agentsBesideEyes.dropFirst().sink { [weak self] _ in
            // The setting changes after this runs.
            DispatchQueue.main.async {
                guard let self else { return }
                if !self.settings.agentsBesideEyes {
                    self.activities.clearFinished(keeping: FinishedWork(builds: self.activities.finished.builds))
                }
                self.updateWatching()
            }
        }
        updateWatching()
    }

    /// Call when the Agents tab appears or disappears.
    func setVisible(_ visible: Bool) {
        guard viewers.set(visible) != .unchanged else { return }
        updateWatching()
    }

    func open(_ session: AgentSession) {
        guard let link = session.link else { return }
        NSWorkspace.shared.open(link)
    }

    // MARK: - Watching

    private func updateWatching() {
        guard settings.agentsBesideEyes || viewers.isActive else {
            watcher = nil
            watch = AgentWatch()
            followExits(of: [])
            updateCounts()
            return
        }
        if watcher == nil {
            watcher = FolderWatcher(folder: sessionsFolder) { [weak self] in self?.refresh() }
        }
        updateCounts()
        refresh()
    }

    private func refresh() {
        // A change during a look starts one more after it, however many there were.
        guard !inFlight else {
            changedInFlight = true
            return
        }
        inFlight = true
        let readsChats = viewers.isActive
        queue.async { [weak self] in
            guard let self else { return }
            let result = self.reader.read()
            let live = AgentLists.live(result.records)
            let recent = readsChats ? AgentLists.recent(self.chats.read(), live: live) : nil
            DispatchQueue.main.async { self.apply(result, live: live, recent: recent) }
        }
    }

    /// Only what changed is published, so an unchanged look redraws nothing.
    private func apply(_ result: LiveSessionReader.Result, live: [AgentSession], recent: [AgentSession]?) {
        inFlight = false
        if self.live != live { self.live = live }
        if let recent {
            if self.recent != recent { self.recent = recent }
            if !hasLoaded { hasLoaded = true }
        }
        if isUnreadable != result.isUnreadable { isUnreadable = result.isUnreadable }
        updateCounts()
        if watcher != nil {
            announceDone(in: result.records)
            announceWaiting(in: live)
            followExits(of: Set(result.records.map(\.pid)))
        }
        if changedInFlight {
            changedInFlight = false
            if watcher != nil { refresh() }
        }
    }

    private func announceDone(in records: [LiveSessionRecord]) {
        let done = watch.newlyDone(in: records)
        guard settings.agentsBesideEyes, !done.isEmpty else { return }
        activities.post(finished: FinishedWork(sessions: done), as: .agentsDone(count: done.count), duration: AgentWatch.doneSeconds)
    }

    private func announceWaiting(in sessions: [AgentSession]) {
        let waiting = watch.newlyWaiting(in: sessions)
        guard settings.agentsBesideEyes, !waiting.isEmpty else { return }
        callForAnswer(count: waiting.count)
        for id in waiting {
            let reminder = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.reminders[id] = nil
                self.callForAnswer(count: self.waitingCount)
            }
            reminders[id]?.cancel()
            reminders[id] = reminder
            DispatchQueue.main.asyncAfter(deadline: .now() + reminderDelay, execute: reminder)
        }
    }

    private func callForAnswer(count: Int) {
        activities.post(.agentsWaiting(count: count), duration: AgentWatch.waitingSeconds)
        if settings.agentSound { playSound() }
    }

    /// An answered or closed session needs no reminder.
    private func cancelReminders(except waiting: Set<String>) {
        for (id, reminder) in reminders where !waiting.contains(id) {
            reminder.cancel()
            reminders[id] = nil
        }
    }

    private func updateCounts() {
        let shown = settings.agentsBesideEyes ? live : []
        let running = shown.filter(\.isRunning).count
        if runningCount != running { runningCount = running }
        cancelReminders(except: Set(shown.filter(\.isWaiting).map(\.id)))
        let waiting = shown.filter(\.isWaiting).count
        guard waitingCount != waiting else { return }
        waitingCount = waiting
        // Answered already: "Needs you" would no longer be true.
        if waiting == 0 { activities.clear(kindOf: .agentsWaiting(count: 0)) }
    }

    /// A session that crashes leaves its file saying "busy"; the kernel says when it ends.
    private func followExits(of pids: Set<Int32>) {
        for (pid, source) in exits where !pids.contains(pid) {
            source.cancel()
            exits[pid] = nil
        }
        for pid in pids where exits[pid] == nil {
            let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
            source.setEventHandler { [weak self] in self?.refresh() }
            source.resume()
            exits[pid] = source
        }
    }
}
