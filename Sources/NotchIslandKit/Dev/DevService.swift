import AppKit
import Combine
import Darwin
import os

struct RepoSnapshot: Identifiable, Equatable {
    let url: URL
    /// nil when `git status` failed.
    let status: RepoStatus?
    let lastCommit: LastCommit?
    /// The name shown on the row; see `RepoLabels`.
    let label: String

    var id: URL { url }
    var name: String { url.lastPathComponent }
}

/// Listening ports, terminal commands, containers and git repositories for the Dev tab. Polls only while the tab is visible;
/// every command runs off the main thread.
final class DevService: ObservableObject {
    @Published private(set) var ports: [ListeningPort] = []
    /// Commands running in terminals; nil until the first look.
    @Published private(set) var jobs: [TerminalJob]?
    @Published private(set) var containers = ContainersPhase.loading
    @Published private(set) var repos: [RepoSnapshot] = []
    @Published private(set) var folderExists = true
    @Published private(set) var pulling: Set<URL> = []
    @Published private(set) var pullFailed: Set<URL> = []
    /// Rows whose stop request was refused or failed.
    @Published private(set) var stopFailed: Set<String> = []
    @Published private(set) var confirmation = StopConfirmation()
    @Published private(set) var now = Date()

    static let portInterval: TimeInterval = 3
    static let containerInterval: TimeInterval = 5
    static let repoInterval: TimeInterval = 10

    private let settings: AppSettings
    private let dockerCandidates: [String]
    private let queue = DispatchQueue(label: "dev.notchisland.devtab", qos: .utility)
    /// Its own queue: a Docker that doesn't answer must not hold up the rest.
    private let dockerQueue = DispatchQueue(label: "dev.notchisland.devtab.docker", qos: .utility)
    private var timers: [Timer] = []
    private var folderObserver: AnyCancellable?
    private var portsInFlight = false
    private var reposInFlight = false
    private var jobsInFlight = false
    private var containersInFlight = false
    private let log = Logger(subsystem: "dev.notchisland.app", category: "dev")

    /// - Parameter dockerCandidates: where to look for the `docker` command, in order.
    init(settings: AppSettings, dockerCandidates: [String] = DockerPS.candidates(home: NSHomeDirectory())) {
        self.settings = settings
        self.dockerCandidates = dockerCandidates
        folderObserver = settings.$devFolders.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshRepos() }
        }
    }

    var folderURLs: [URL] { settings.devFolders.map { URL(fileURLWithPath: $0, isDirectory: true) } }

    /// Call when the tab appears or disappears.
    private var viewers = ViewerCount()

    func setVisible(_ visible: Bool) {
        switch viewers.set(visible) {
        case .unchanged: return
        case .stopped:
            timers.forEach { $0.invalidate() }
            timers = []
            return
        case .started: break
        }
        refreshPorts()
        refreshJobs()
        refreshContainers()
        refreshRepos()
        timers = [
            Timer.scheduledTimer(withTimeInterval: Self.portInterval, repeats: true) { [weak self] _ in
                self?.refreshPorts()
                self?.refreshJobs()
            },
            Timer.scheduledTimer(withTimeInterval: Self.containerInterval, repeats: true) { [weak self] _ in self?.refreshContainers() },
            Timer.scheduledTimer(withTimeInterval: Self.repoInterval, repeats: true) { [weak self] _ in self?.refreshRepos() },
        ]
        timers.forEach { $0.tolerance = 0.5 }
    }

    deinit {
        timers.forEach { $0.invalidate() }
    }

    // MARK: - Ports

    func refreshPorts() {
        guard !portsInFlight else { return }
        portsInFlight = true
        queue.async { [weak self] in
            let ports = Self.scanPorts()
            DispatchQueue.main.async {
                self?.portsInFlight = false
                if let ports, ports != self?.ports { self?.ports = ports }
            }
        }
    }

    func isArmed(_ port: ListeningPort) -> Bool {
        confirmation.isArmed(port.id, now: now)
    }

    /// First tap arms the row, the second (within 3 s) sends SIGTERM.
    func tapStop(_ port: ListeningPort) {
        now = Date()
        stopFailed.remove(port.id)
        guard confirmation.tap(port.id, now: now) else {
            // Redraw once the confirmation runs out, so the row goes back to "Stop".
            DispatchQueue.main.asyncAfter(deadline: .now() + StopConfirmation.window + 0.1) { [weak self] in
                self?.now = Date()
            }
            return
        }
        guard port.isOwn else { return }
        queue.async { [weak self] in
            // The process may have exited and its pid been reused since the list was drawn.
            let stopped: Bool
            if let current = Self.scanPorts(), PortStopper.isStillListening(port, in: current) {
                stopped = kill(port.pid, SIGTERM) == 0
            } else {
                stopped = false
            }
            DispatchQueue.main.async {
                if !stopped {
                    self?.log.notice("Stop request for a listening port was not sent")
                    self?.stopFailed.insert(port.id)
                }
                // Give the process a moment to close its socket.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.refreshPorts() }
            }
        }
    }

    func openInBrowser(_ port: ListeningPort) {
        guard let url = URL(string: "http://localhost:\(port.port)") else { return }
        NSWorkspace.shared.open(url)
    }

    private static func scanPorts() -> [ListeningPort]? {
        // lsof exits 1 when nothing is listening; treat that as an empty list.
        let output = CommandRunner.run(LsofParser.command) ?? ""
        let home = NSHomeDirectory()
        return LsofParser.parse(output, currentUser: getuid()).map { port in
            var port = port
            port.isFromApp = ProcessLookup.path(of: port.pid).map { InstalledPrograms.contains($0, home: home) } ?? false
            return port
        }
    }

    // MARK: - Terminals

    func refreshJobs() {
        guard !jobsInFlight else { return }
        jobsInFlight = true
        queue.async { [weak self] in
            let jobs = CommandRunner.run(TerminalJobs.command).map { output in
                TerminalJobs.parse(output, currentUser: getuid()).map { job in
                    var job = job
                    job.folder = ProcessLookup.folder(of: job.pid)
                    return job
                }
            }
            DispatchQueue.main.async {
                self?.jobsInFlight = false
                if let jobs, jobs != self?.jobs { self?.jobs = jobs }
            }
        }
    }

    /// Brings the app the command runs in to the front.
    func showTerminal(of job: TerminalJob) {
        guard let host = job.host,
              let app = host.appPath.map({ URL(fileURLWithPath: $0) })
                ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.terminalBundleIDs[0]) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - Containers

    func refreshContainers() {
        guard !containersInFlight else { return }
        containersInFlight = true
        let candidates = dockerCandidates
        dockerQueue.async { [weak self] in
            let phase: ContainersPhase
            if let docker = candidates.first(where: FileManager.default.isExecutableFile) {
                phase = CommandRunner.run(DockerPS.command(executable: docker)).map { .list(DockerPS.parse($0)) } ?? .unavailable
            } else {
                phase = .notInstalled
            }
            DispatchQueue.main.async {
                self?.containersInFlight = false
                if phase != self?.containers { self?.containers = phase }
            }
        }
    }

    // MARK: - Repositories

    func refreshRepos() {
        guard !reposInFlight else { return }
        reposInFlight = true
        let folders = folderURLs
        queue.async { [weak self] in
            let exists = folders.contains { folder in
                var isDirectory: ObjCBool = false
                return FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) && isDirectory.boolValue
            }
            let urls = RepoScanner.repos(in: folders)
            let labels = RepoLabels.labels(for: urls)
            let snapshots = urls.map { Self.snapshot($0, label: labels[$0] ?? $0.lastPathComponent) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.reposInFlight = false
                if self.folderExists != exists { self.folderExists = exists }
                if self.repos != snapshots { self.repos = snapshots }
            }
        }
    }

    func pull(_ repo: RepoSnapshot) {
        guard !pulling.contains(repo.url) else { return }
        pulling.insert(repo.url)
        pullFailed.remove(repo.url)
        // Not on `queue`: a slow remote must not hold up the rest of the tab.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = CommandRunner.run(GitCommand.pull(repo: repo.url)) != nil
            let snapshot = Self.snapshot(repo.url, label: repo.label)
            DispatchQueue.main.async {
                guard let self else { return }
                self.pulling.remove(repo.url)
                if !ok { self.pullFailed.insert(repo.url) }
                if let index = self.repos.firstIndex(where: { $0.url == repo.url }) {
                    self.repos[index] = snapshot
                }
            }
        }
    }

    /// Preferred first: iTerm2, or macOS's own Terminal where it isn't installed.
    private static let terminalBundleIDs = [TerminalHost.iTermBundleID, "com.apple.Terminal"]

    /// Opens a terminal window in the repository's folder.
    func openInTerminal(_ repo: RepoSnapshot) {
        guard let terminal = Self.terminalBundleIDs.lazy
            .compactMap({ NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }).first else { return }
        NSWorkspace.shared.open([repo.url], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }

    func revealInFinder(_ repo: RepoSnapshot) {
        NSWorkspace.shared.activateFileViewerSelecting([repo.url])
    }

    private static func snapshot(_ url: URL, label: String) -> RepoSnapshot {
        RepoSnapshot(
            url: url,
            status: CommandRunner.run(GitCommand.status(repo: url)).flatMap(GitStatusParser.parse),
            lastCommit: CommandRunner.run(GitCommand.lastCommit(repo: url)).flatMap(GitStatusParser.parseLastCommit),
            label: label
        )
    }
}

/// Facts about a running process, straight from the kernel.
private enum ProcessLookup {
    static func path(of pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    static func folder(of pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
