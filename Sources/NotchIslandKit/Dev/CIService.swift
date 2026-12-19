import AppKit
import Combine

/// GitHub Actions runs of the Dev folder's repositories, read through the GitHub CLI so the
/// app never holds a token.
///
/// It looks every 20 s while something builds, every 30 s while a CI card is on screen and
/// every 2 minutes otherwise (only while "Watch CI in the background" is on), and never while
/// the screens sleep or are locked. Every command runs off the main thread.
final class CIService: ObservableObject {
    @Published private(set) var phase: CIPhase = .loading
    /// Your open pull requests and review requests, read with every full look.
    @Published private(set) var prPhase: PRPhase = .loading
    /// Rows waiting for the second click of a re-run.
    @Published private(set) var confirmation = StopConfirmation()
    @Published private(set) var now = Date()
    @Published private(set) var rerunning: Set<Int> = []
    @Published private(set) var rerunFailed: Set<Int> = []

    private let settings: AppSettings
    private let activities: LiveActivityCenter
    private let queue = DispatchQueue(label: "dev.notchisland.ci", qos: .utility)
    private var viewers = ViewerCount()
    private var timer: Timer?
    private var inFlight = false
    /// Last runs per repository slug, kept when a later call for that repository fails.
    private var runsByRepo: [String: [CIRun]] = [:]
    private var runWatch = CIRunWatch()
    private var reviewWatch = PRReviewWatch()
    private var screensAsleep = false
    private var locked = false
    private var observers: [NSObjectProtocol] = []
    private var settingsObservers: [AnyCancellable] = []
    /// When every repository was last asked; between full looks only building ones are.
    private var lastFullLook = Date.distantPast
    /// The GitHub repository of each folder, read once. Touched only on `queue`.
    private var remotes: [URL: GitHubRepo?] = [:]

    init(settings: AppSettings, activities: LiveActivityCenter) {
        self.settings = settings
        self.activities = activities
    }

    deinit {
        timer?.invalidate()
        observers.forEach {
            NSWorkspace.shared.notificationCenter.removeObserver($0)
            DistributedNotificationCenter.default().removeObserver($0)
        }
    }

    /// Starts watching in the background (if the setting is on) and follows sleep and lock.
    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        let watch: (NotificationCenter, Notification.Name, @escaping (CIService) -> Void) -> NSObjectProtocol = { center, name, change in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                change(self)
                self.pollingConditionsChanged()
            }
        }
        observers = [
            watch(workspace, NSWorkspace.screensDidSleepNotification) { $0.screensAsleep = true },
            watch(workspace, NSWorkspace.screensDidWakeNotification) { $0.screensAsleep = false },
            watch(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.locked = true },
            watch(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.locked = false },
            watch(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")) { $0.locked = true },
            watch(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked")) { $0.locked = false },
        ]
        settingsObservers = [
            settings.$ciWatchInBackground.dropFirst().sink { [weak self] watches in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if !watches { self.activities.clearFinished(keeping: FinishedWork(sessions: self.activities.finished.sessions)) }
                    self.pollingConditionsChanged()
                }
            },
            settings.$devFolders.dropFirst().sink { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            },
        ]
        refresh()
    }

    /// Call when a CI card (Dev tab or Island) appears or disappears.
    func setVisible(_ visible: Bool) {
        switch viewers.set(visible) {
        case .unchanged: return
        case .started:
            // A remote may have changed while nobody was looking.
            queue.async { self.remotes = [:] }
            refresh()
        case .stopped:
            scheduleNext()
        }
    }

    private var shouldPoll: Bool {
        CIPolling.shouldPoll(watchInBackground: settings.ciWatchInBackground, visible: viewers.isActive, screensAsleep: screensAsleep || locked)
    }

    private func pollingConditionsChanged() {
        if shouldPoll { refresh() } else { scheduleNext() }
    }

    func refresh() {
        guard shouldPoll else {
            scheduleNext()
            return
        }
        guard !inFlight else { return }
        inFlight = true
        timer?.invalidate()
        let folders = settings.devFolders.map { URL(fileURLWithPath: $0, isDirectory: true) }
        let previous = runsByRepo
        let building = Set(previous.filter { $0.value.contains { $0.state == .running } }.keys)
        let sinceFullLook = Date().timeIntervalSince(lastFullLook)
        let visible = viewers.isActive
        queue.async { [weak self] in
            guard let self else { return }
            let result = self.load(folders: folders, previous: previous) { all in
                CIPolling.repositoriesToAsk(all, building: building, sinceFullLook: sinceFullLook, visible: visible)
            }
            DispatchQueue.main.async { self.apply(result) }
        }
    }

    /// The parser only keeps https://github.com links.
    func open(_ run: CIRun) {
        NSWorkspace.shared.open(run.url)
    }

    /// How long `run` will likely take, from the runs last read.
    func expectedDuration(of run: CIRun) -> TimeInterval? {
        CIEstimate.expected(for: run, among: runsByRepo[run.slug] ?? [])
    }

    // MARK: - Results

    private struct LoadResult {
        let phase: CIPhase
        let runsByRepo: [String: [CIRun]]
        /// Repositories read this time.
        let read: Set<String>
        let wasFull: Bool
        /// nil when not asked this time; `.some(nil)` when asking failed.
        var pullRequests: [PullRequest]?? = nil
    }

    private func apply(_ result: LoadResult) {
        inFlight = false
        if result.wasFull { lastFullLook = Date() }
        runsByRepo = result.runsByRepo
        let all = result.runsByRepo.values.flatMap { $0 }
        if case .runs = result.phase {
            let results = runWatch.newResults(in: all.filter { result.read.contains($0.slug) }, repos: result.read)
            if let failed = CIActivity.failed(results.failed) {
                activities.post(failed, duration: CIActivity.failureSeconds)
            }
            if let passed = CIActivity.passed(results.passed) {
                activities.post(finished: FinishedWork(builds: Set(results.passed.map(\.id))), as: passed, duration: CIActivity.passSeconds)
            }
        }
        if let asked = result.pullRequests {
            apply(pullRequests: asked)
        }
        // Only what changed is published, so an unchanged look redraws nothing.
        if phase != result.phase { phase = result.phase }
        scheduleNext()
    }

    private func apply(pullRequests: [PullRequest]?) {
        guard let pullRequests else {
            // A failed look keeps the list it had.
            if prPhase == .loading { prPhase = .unavailable }
            return
        }
        if let request = PRActivity.reviewRequested(reviewWatch.newRequests(in: pullRequests)) {
            activities.post(request, duration: PRActivity.seconds)
        }
        let next = PRPhase.list(pullRequests)
        if prPhase != next { prPhase = next }
    }

    /// The parser only keeps https://github.com links.
    func open(_ pullRequest: PullRequest) {
        NSWorkspace.shared.open(pullRequest.url)
    }

    /// Schedules the next look, or stops and clears the closed notch's CI activity.
    private func scheduleNext() {
        timer?.invalidate()
        timer = nil
        let running = CIActivity.running(runsByRepo.values.flatMap { $0 })
        guard shouldPoll else {
            activities.clear(kindOf: .ciRunning(count: 0))
            return
        }
        if let running {
            activities.post(running)
        } else {
            activities.clear(kindOf: .ciRunning(count: 0))
        }
        guard !inFlight else { return }
        let interval = CIPolling.interval(hasRunning: running != nil, visible: viewers.isActive)
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.refresh() }
        timer.tolerance = interval / 10
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Runs on `queue`.
    private func load(folders roots: [URL], previous: [String: [CIRun]], choose: ([String]) -> [String]) -> LoadResult {
        guard let gh = GhCommand.locate() else {
            return LoadResult(phase: .ghMissing, runsByRepo: [:], read: [], wasFull: true)
        }
        let folders = RepoScanner.repos(in: roots)
        remotes = remotes.filter { folders.contains($0.key) }
        // Two clones of one repository are asked about once.
        var repos: [GitHubRepo] = []
        for url in folders {
            if remotes[url] == nil {
                // updateValue keeps a nil result: "not on GitHub" is remembered too.
                remotes.updateValue(CommandRunner.run(GitCommand.originURL(repo: url)).flatMap(GitHubRemote.parse), forKey: url)
            }
            guard let repo = remotes[url] ?? nil, !repos.contains(repo) else { continue }
            repos.append(repo)
        }

        let chosen = Set(choose(repos.map(\.slug)))
        let asked = repos.filter { chosen.contains($0.slug) }
        let isFull = asked.count == repos.count
        let lock = NSLock()
        var fetched: [String: [CIRun]] = [:]
        var pullRequests: [PullRequest]?
        // Pull requests are read with every full look, alongside the repositories.
        DispatchQueue.concurrentPerform(iterations: asked.count + (isFull ? 1 : 0)) { index in
            guard index < asked.count else {
                let read = CommandRunner.run(GhCommand.pullRequests(executable: gh)).flatMap(GhPullRequestParser.parse)
                lock.lock()
                pullRequests = read
                lock.unlock()
                return
            }
            let repo = asked[index]
            guard let output = CommandRunner.run(GhCommand.runList(repo, executable: gh)),
                  let runs = GhRunParser.parse(output, repo: repo) else { return }
            lock.lock()
            fetched[repo.slug] = runs
            lock.unlock()
        }

        var runsByRepo: [String: [CIRun]] = [:]
        for repo in repos {
            runsByRepo[repo.slug] = fetched[repo.slug] ?? previous[repo.slug]
        }
        let phase = CIPhase.resolve(
            ghFound: true,
            repoCount: repos.count,
            // A partial look that failed keeps showing what the full one found.
            loadedAny: !fetched.isEmpty || (asked.count < repos.count && !runsByRepo.isEmpty),
            runs: CIRunSelection.visible(runsByRepo)
        )
        return LoadResult(
            phase: phase, runsByRepo: runsByRepo, read: Set(fetched.keys), wasFull: isFull,
            pullRequests: isFull ? .some(pullRequests) : nil
        )
    }

    // MARK: - Re-run

    func isArmed(_ run: CIRun) -> Bool {
        confirmation.isArmed(String(run.id), now: now)
    }

    /// First click arms the row, the second (within 3 s) re-runs the failed jobs.
    func tapRerun(_ run: CIRun) {
        guard run.canRerun, !rerunning.contains(run.id) else { return }
        now = Date()
        rerunFailed.remove(run.id)
        guard confirmation.tap(String(run.id), now: now) else {
            // Redraw once the confirmation runs out, so the button goes back to "↻".
            DispatchQueue.main.asyncAfter(deadline: .now() + StopConfirmation.window + 0.1) { [weak self] in
                self?.now = Date()
            }
            return
        }
        rerunning.insert(run.id)
        // Not on `queue`: a click must not wait behind a slow look.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = GhCommand.locate().flatMap { CommandRunner.run(GhCommand.rerun(run, executable: $0)) } != nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.rerunning.remove(run.id)
                guard ok else {
                    self.rerunFailed.insert(run.id)
                    return
                }
                // GitHub takes a moment to queue the jobs again.
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.refresh() }
            }
        }
    }
}
