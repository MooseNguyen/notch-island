import Foundation

/// A repository on github.com, as `gh -R` expects it.
struct GitHubRepo: Hashable {
    let owner: String
    let name: String

    var slug: String { owner + "/" + name }
}

/// Reads the GitHub repository from a git remote URL.
enum GitHubRemote {
    private static let host = "github.com"
    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")

    /// Accepts `git@github.com:o/r.git`, `https://github.com/o/r(.git)` and
    /// `ssh://git@github.com/o/r.git`. Anything else, or a name that `gh` could read as an
    /// option, gives nil: the result ends up on gh's command line.
    static func parse(_ remote: String) -> GitHubRepo? {
        let remote = remote.trimmingCharacters(in: .whitespacesAndNewlines)
        let path: String
        if remote.hasPrefix("git@\(host):") {
            path = String(remote.dropFirst("git@\(host):".count))
        } else if let url = URL(string: remote), url.host == host, ["https", "ssh"].contains(url.scheme) {
            path = url.path
        } else {
            return nil
        }
        var trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.hasSuffix(".git") { trimmed.removeLast(4) }
        let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, parts.allSatisfy(isSafe) else { return nil }
        return GitHubRepo(owner: parts[0], name: parts[1])
    }

    private static func isSafe(_ part: String) -> Bool {
        !part.isEmpty && !part.hasPrefix("-") && part != "." && part != ".."
            && part.unicodeScalars.allSatisfy(allowed.contains)
    }
}

enum CIRunState: Equatable {
    /// `neutral` covers skipped, neutral and anything GitHub adds later.
    case running, success, failure, cancelled, neutral

    init(status: String, conclusion: String) {
        guard status == "completed" else {
            self = .running
            return
        }
        switch conclusion {
        case "success": self = .success
        case "failure", "timed_out", "startup_failure", "action_required": self = .failure
        case "cancelled": self = .cancelled
        default: self = .neutral
        }
    }
}

/// One GitHub Actions workflow run.
struct CIRun: Identifiable, Equatable {
    let id: Int
    /// The repository's name, shown on the row.
    let repo: String
    /// `owner/name`, for `gh -R`.
    let slug: String
    let workflow: String
    let branch: String
    let title: String
    let state: CIRunState
    let createdAt: Date
    let url: URL
    var startedAt: Date? = nil
    /// When anything last changed; for a finished run, about when it ended.
    var updatedAt: Date? = nil

    /// How long a finished run took.
    var duration: TimeInterval? {
        guard state != .running, let startedAt, let updatedAt, updatedAt >= startedAt else { return nil }
        return updatedAt.timeIntervalSince(startedAt)
    }

    /// Failed jobs can be run again; a cancelled run counts its jobs as failed.
    var canRerun: Bool { state == .failure || state == .cancelled }
}

/// Reads `gh run list --json` output.
enum GhRunParser {
    private struct Raw: Decodable {
        let databaseId: Int
        let status: String
        let conclusion: String
        let workflowName: String
        let headBranch: String
        let displayTitle: String
        let createdAt: String
        let url: String
        let startedAt: String?
        let updatedAt: String?
    }

    /// nil when the output is not the expected JSON. Runs whose link does not point to
    /// https://github.com are dropped, since a click opens it.
    static func parse(_ json: String, repo: GitHubRepo) -> [CIRun]? {
        guard let raws = try? JSONDecoder().decode([Raw].self, from: Data(json.utf8)) else { return nil }
        let dates = ISO8601DateFormatter()
        return raws.compactMap { raw in
            guard let date = dates.date(from: raw.createdAt),
                  let url = URL(string: raw.url), url.scheme == "https", url.host == "github.com" else { return nil }
            return CIRun(
                id: raw.databaseId,
                repo: repo.name,
                slug: repo.slug,
                workflow: raw.workflowName,
                branch: raw.headBranch,
                title: raw.displayTitle,
                state: CIRunState(status: raw.status, conclusion: raw.conclusion),
                createdAt: date,
                url: url,
                startedAt: raw.startedAt.flatMap(dates.date(from:)),
                updatedAt: raw.updatedAt.flatMap(dates.date(from:))
            )
        }
    }
}

enum CIRunSelection {
    /// Every queued or running run, then the newest finished run of each repository; each
    /// group newest first.
    static func visible(_ runsByRepo: [String: [CIRun]]) -> [CIRun] {
        let all = runsByRepo.values.flatMap { $0 }
        let running = all.filter { $0.state == .running }
        let finished = runsByRepo.values.compactMap { runs in
            runs.filter { $0.state != .running }.max(by: isOlder)
        }
        return running.sorted(by: isNewer) + finished.sorted(by: isNewer)
    }

    private static func isOlder(_ a: CIRun, _ b: CIRun) -> Bool {
        (a.createdAt, a.id) < (b.createdAt, b.id)
    }

    private static func isNewer(_ a: CIRun, _ b: CIRun) -> Bool {
        isOlder(b, a)
    }
}

/// What the CI card shows.
enum CIPhase: Equatable {
    case loading
    case ghMissing
    case noRepos
    /// Every call failed: offline, signed out of gh, or GitHub is down.
    case unavailable
    case runs([CIRun])

    static func resolve(ghFound: Bool, repoCount: Int, loadedAny: Bool, runs: [CIRun]) -> CIPhase {
        if !ghFound { return .ghMissing }
        if repoCount == 0 { return .noRepos }
        if !loadedAny { return .unavailable }
        return .runs(runs)
    }
}

/// The GitHub CLI commands the CI card runs.
enum GhCommand {
    /// Apps opened from Finder don't get Homebrew's PATH, so gh is looked up by path.
    static let candidates = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]
    static let fields = "databaseId,status,conclusion,workflowName,headBranch,displayTitle,createdAt,startedAt,updatedAt,url"

    static func locate(isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)) -> String? {
        candidates.first(where: isExecutable)
    }

    static func runList(_ repo: GitHubRepo, executable: String) -> Command {
        gh(executable, ["run", "list", "-R", repo.slug, "--limit", "5", "--json", fields])
    }

    /// Runs the failed jobs again. The slug was checked by `GitHubRemote` when the run was read.
    static func rerun(_ run: CIRun, executable: String) -> Command {
        gh(executable, ["run", "rerun", String(run.id), "--failed", "-R", run.slug])
    }

    /// Your open pull requests and those waiting for your review, in one call.
    static func pullRequests(executable: String) -> Command {
        gh(executable, ["api", "graphql", "-f", "query=" + PullRequestQuery.text])
    }

    private static func gh(_ executable: String, _ arguments: [String]) -> Command {
        Command(
            executable: executable,
            arguments: arguments,
            environment: ["GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1"],
            timeout: 15
        )
    }
}

/// How often to ask GitHub. Each look is one `gh` process per repository, so the app looks
/// often only while something is building or the card is on screen.
enum CIPolling {
    static let running: TimeInterval = 20
    static let visible: TimeInterval = 30
    static let background: TimeInterval = 120

    static func interval(hasRunning: Bool, visible isVisible: Bool) -> TimeInterval {
        if hasRunning { return running }
        return isVisible ? visible : background
    }

    /// Between full looks (every 30 s on screen, 2 minutes otherwise) only the repositories with
    /// a build going are asked again; each ask is a `gh` process (~0.1 s of CPU).
    static func repositoriesToAsk(_ all: [String], building: Set<String>, sinceFullLook: TimeInterval, visible isVisible: Bool) -> [String] {
        let fullEvery = isVisible ? visible : background
        guard !building.isEmpty, sinceFullLook < fullEvery else { return all }
        return all.filter(building.contains)
    }

    /// Nobody sees a result while the screens sleep or are locked.
    static func shouldPoll(watchInBackground: Bool, visible: Bool, screensAsleep: Bool) -> Bool {
        !screensAsleep && (watchInBackground || visible)
    }
}

/// Picks out runs that failed since the last look. Each repository's first look is only a
/// baseline, so old failures (at launch, or in a repository just cloned) are not announced.
struct CIRunWatch {
    struct Results: Equatable {
        var failed: [CIRun] = []
        var passed: [CIRun] = []
    }

    private var lastStates: [String: [Int: CIRunState]] = [:]

    /// Runs that just failed or just passed. Nothing is news at a repository's first look, so
    /// results already there when the app starts, or when a repository is added, are not.
    /// `repos` names repositories read this time even if they have no runs yet, so the very
    /// first run of a new workflow counts.
    mutating func newResults(in runs: [CIRun], repos: Set<String> = []) -> Results {
        var byRepo = Dictionary(grouping: runs, by: \.slug)
        for slug in repos where byRepo[slug] == nil { byRepo[slug] = [] }
        var results = Results()
        for (slug, repoRuns) in byRepo {
            if let last = lastStates[slug] {
                let changed = repoRuns.filter { last[$0.id] != $0.state }
                results.failed += changed.filter { $0.state == .failure }
                results.passed += changed.filter { $0.state == .success }
            }
            lastStates[slug] = Dictionary(repoRuns.map { ($0.id, $0.state) }) { first, _ in first }
        }
        results.failed.sort { $0.id < $1.id }
        results.passed.sort { $0.id < $1.id }
        return results
    }
}

/// The closed notch's view of CI.
enum CIActivity {
    static let failureSeconds: TimeInterval = 6
    static let passSeconds: TimeInterval = 4

    /// Names the newest failure, and how many failed at once.
    static func failed(_ runs: [CIRun]) -> LiveActivity? {
        guard let newest = runs.max(by: { $0.createdAt < $1.createdAt }) else { return nil }
        return .ciFailed(repo: newest.repo, count: runs.count)
    }

    /// Names the newest pass, and how many passed at once.
    static func passed(_ runs: [CIRun]) -> LiveActivity? {
        guard let newest = runs.max(by: { $0.createdAt < $1.createdAt }) else { return nil }
        return .ciPassed(repo: newest.repo, count: runs.count)
    }

    /// The number of builds going, and for a single one the minutes it likely has left.
    static func running(_ runs: [CIRun], now: Date = Date()) -> LiveActivity? {
        let building = runs.filter { $0.state == .running }
        guard let first = building.first else { return nil }
        guard building.count == 1,
              let remaining = CIProgress(run: first, expected: CIEstimate.expected(for: first, among: runs), now: now).remaining,
              remaining > 0 else { return .ciRunning(count: building.count) }
        return .ciRunning(count: 1, minutesLeft: Int((remaining / 60).rounded(.up)))
    }
}
