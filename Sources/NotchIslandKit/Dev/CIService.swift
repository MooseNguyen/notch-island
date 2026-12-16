import AppKit
import Combine

/// GitHub Actions runs of the Dev folder's repositories, read through the GitHub CLI so the
/// app never holds a token. Polls only while the CI card is visible; every command runs off
/// the main thread.
final class CIService: ObservableObject {
    @Published private(set) var phase: CIPhase = .loading

    static let interval: TimeInterval = 30

    private let settings: AppSettings
    private let queue = DispatchQueue(label: "dev.notchisland.ci", qos: .utility)
    private var viewers = ViewerCount()
    private var timer: Timer?
    private var inFlight = false
    /// Last runs per repository slug, kept when a later call for that repository fails.
    private var runsByRepo: [String: [CIRun]] = [:]
    private var folderObserver: AnyCancellable?

    init(settings: AppSettings) {
        self.settings = settings
        folderObserver = settings.$devFolder.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.viewers.isActive else { return }
                self.refresh()
            }
        }
    }

    deinit {
        timer?.invalidate()
    }

    /// Call when the card appears or disappears.
    func setVisible(_ visible: Bool) {
        switch viewers.set(visible) {
        case .unchanged: return
        case .stopped:
            timer?.invalidate()
            timer = nil
            return
        case .started: break
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 2
    }

    func refresh() {
        guard !inFlight else { return }
        inFlight = true
        let folder = URL(fileURLWithPath: settings.devFolder, isDirectory: true)
        let previous = runsByRepo
        queue.async { [weak self] in
            let result = Self.load(folder: folder, previous: previous)
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlight = false
                self.runsByRepo = result.runsByRepo
                // Assigned every time so the rows' relative times move on.
                self.phase = result.phase
            }
        }
    }

    /// The parser only keeps https://github.com links.
    func open(_ run: CIRun) {
        NSWorkspace.shared.open(run.url)
    }

    private static func load(folder: URL, previous: [String: [CIRun]]) -> (phase: CIPhase, runsByRepo: [String: [CIRun]]) {
        guard let gh = GhCommand.locate() else {
            return (.ghMissing, [:])
        }
        // Two clones of one repository are asked about once.
        var repos: [GitHubRepo] = []
        for url in RepoScanner.repos(in: folder) {
            guard let remote = CommandRunner.run(GitCommand.originURL(repo: url)),
                  let repo = GitHubRemote.parse(remote), !repos.contains(repo) else { continue }
            repos.append(repo)
        }

        let lock = NSLock()
        var fetched: [String: [CIRun]] = [:]
        DispatchQueue.concurrentPerform(iterations: repos.count) { index in
            let repo = repos[index]
            guard let output = CommandRunner.run(GhCommand.runList(repo, executable: gh)),
                  let runs = GhRunParser.parse(output, repo: repo.name) else { return }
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
            loadedAny: !fetched.isEmpty,
            runs: CIRunSelection.visible(runsByRepo)
        )
        return (phase, runsByRepo)
    }
}
