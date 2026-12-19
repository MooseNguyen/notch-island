import AppKit
import Combine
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

/// Listening ports and git repositories for the Dev tab. Polls only while the tab is visible;
/// every command runs off the main thread.
final class DevService: ObservableObject {
    @Published private(set) var ports: [ListeningPort] = []
    @Published private(set) var repos: [RepoSnapshot] = []
    @Published private(set) var folderExists = true
    @Published private(set) var fetching: Set<URL> = []
    @Published private(set) var fetchFailed: Set<URL> = []
    /// Rows whose stop request was refused or failed.
    @Published private(set) var stopFailed: Set<String> = []
    @Published private(set) var confirmation = StopConfirmation()
    @Published private(set) var now = Date()

    static let portInterval: TimeInterval = 3
    static let repoInterval: TimeInterval = 10

    private let settings: AppSettings
    private let queue = DispatchQueue(label: "dev.notchisland.devtab", qos: .utility)
    private var timers: [Timer] = []
    private var folderObserver: AnyCancellable?
    private var portsInFlight = false
    private var reposInFlight = false
    private let log = Logger(subsystem: "dev.notchisland.app", category: "dev")

    init(settings: AppSettings) {
        self.settings = settings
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
        refreshRepos()
        timers = [
            Timer.scheduledTimer(withTimeInterval: Self.portInterval, repeats: true) { [weak self] _ in self?.refreshPorts() },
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
                if let ports { self?.ports = ports }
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
        return LsofParser.parse(output, currentUser: getuid())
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
                self?.reposInFlight = false
                self?.folderExists = exists
                self?.repos = snapshots
            }
        }
    }

    func fetch(_ repo: RepoSnapshot) {
        guard !fetching.contains(repo.url) else { return }
        fetching.insert(repo.url)
        fetchFailed.remove(repo.url)
        queue.async { [weak self] in
            let ok = CommandRunner.run(GitCommand.fetch(repo: repo.url)) != nil
            let snapshot = Self.snapshot(repo.url, label: repo.label)
            DispatchQueue.main.async {
                guard let self else { return }
                self.fetching.remove(repo.url)
                if !ok { self.fetchFailed.insert(repo.url) }
                if let index = self.repos.firstIndex(where: { $0.url == repo.url }) {
                    self.repos[index] = snapshot
                }
            }
        }
    }

    /// Preferred first: iTerm2, or macOS's own Terminal where it isn't installed.
    private static let terminalBundleIDs = ["com.googlecode.iterm2", "com.apple.Terminal"]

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
