import AppKit
import Observation
import os

/// Checks GitHub Releases for a newer version: on its own once a day in release builds (if
/// the Settings switch is on), or when asked. Only the request itself is sent; the app never
/// downloads or installs anything, it opens the Releases page.
@Observable
final class UpdateService {
    typealias Fetch = (@escaping (Data?) -> Void) -> Void

    private(set) var status: UpdateStatus = .idle
    let build: BuildInfo

    private let settings: AppSettings
    private let activities: LiveActivityCenter
    private let defaults: UserDefaults
    private let fetch: Fetch
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastFailure: Date?
    private let log = Logger(subsystem: "dev.notchisland.app", category: "updates")

    private enum Key {
        static let lastCheck = "lastUpdateCheck"
        static let lastAnnounced = "lastAnnouncedVersion"
    }

    /// How long "Update x.y.z" stays on the notch.
    static let noticeSeconds: TimeInterval = 4
    /// How often the app looks whether a check is due.
    static let timerInterval: TimeInterval = 3600
    /// A release answer is a few kilobytes; anything far bigger is not one.
    static let maxResponseBytes = 200_000

    init(build: BuildInfo = .main, settings: AppSettings, activities: LiveActivityCenter,
         defaults: UserDefaults = .standard, fetch: Fetch? = nil) {
        self.build = build
        self.settings = settings
        self.activities = activities
        self.defaults = defaults
        self.fetch = fetch ?? Self.gitHubFetch()
    }

    var checksAutomatically: Bool { build.isRelease && settings.checkForUpdates }

    func start() {
        checkIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: Self.timerInterval, repeats: true) { [weak self] _ in
            self?.checkIfDue()
        }
    }

    func checkIfDue(now: Date = Date()) {
        guard checksAutomatically,
              UpdateSchedule.isDue(lastCheck: defaults.object(forKey: Key.lastCheck) as? Date, lastFailure: lastFailure, now: now)
        else { return }
        checkNow()
    }

    func checkNow() {
        guard status != .checking else { return }
        status = .checking
        fetch { [weak self] data in self?.handle(data) }
    }

    func openDownloadPage() {
        if case .available(let release) = status {
            NSWorkspace.shared.open(release.page)
        }
    }

    private func handle(_ data: Data?) {
        guard let current = build.version, let release = data.flatMap(GitHubReleases.latest(from:)) else {
            lastFailure = Date()
            status = .failed
            log.notice("Checking for updates failed")
            return
        }
        lastFailure = nil
        defaults.set(Date(), forKey: Key.lastCheck)
        guard release.version > current else {
            status = .upToDate
            return
        }
        status = .available(release)
        let version = release.version.description
        if defaults.string(forKey: Key.lastAnnounced) != version {
            defaults.set(version, forKey: Key.lastAnnounced)
            activities.post(.update(version: version), duration: Self.noticeSeconds)
        }
    }

    /// GitHub's API without credentials (60 requests an hour per address), no cookies or cache.
    private static func gitHubFetch() -> Fetch {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        let session = URLSession(configuration: configuration)
        return { completion in
            var request = URLRequest(url: GitHubReleases.latestURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("NotchIsland", forHTTPHeaderField: "User-Agent")
            session.dataTask(with: request) { data, response, _ in
                let ok = (response as? HTTPURLResponse)?.statusCode == 200
                let body = ok ? data.flatMap { $0.count <= maxResponseBytes ? $0 : nil } : nil
                DispatchQueue.main.async { completion(body) }
            }.resume()
        }
    }
}
