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
    case running, success, failure, neutral

    init(status: String, conclusion: String) {
        guard status == "completed" else {
            self = .running
            return
        }
        switch conclusion {
        case "success": self = .success
        case "failure", "timed_out", "startup_failure", "action_required": self = .failure
        default: self = .neutral
        }
    }
}

/// One GitHub Actions workflow run.
struct CIRun: Identifiable, Equatable {
    let id: Int
    /// The repository's name, shown on the row.
    let repo: String
    let workflow: String
    let branch: String
    let title: String
    let state: CIRunState
    let createdAt: Date
    let url: URL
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
    }

    /// nil when the output is not the expected JSON. Runs whose link does not point to
    /// https://github.com are dropped, since a click opens it.
    static func parse(_ json: String, repo: String) -> [CIRun]? {
        guard let raws = try? JSONDecoder().decode([Raw].self, from: Data(json.utf8)) else { return nil }
        let dates = ISO8601DateFormatter()
        return raws.compactMap { raw in
            guard let date = dates.date(from: raw.createdAt),
                  let url = URL(string: raw.url), url.scheme == "https", url.host == "github.com" else { return nil }
            return CIRun(
                id: raw.databaseId,
                repo: repo,
                workflow: raw.workflowName,
                branch: raw.headBranch,
                title: raw.displayTitle,
                state: CIRunState(status: raw.status, conclusion: raw.conclusion),
                createdAt: date,
                url: url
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
    static let fields = "databaseId,status,conclusion,workflowName,headBranch,displayTitle,createdAt,url"

    static func locate(isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)) -> String? {
        candidates.first(where: isExecutable)
    }

    static func runList(_ repo: GitHubRepo, executable: String) -> Command {
        Command(
            executable: executable,
            arguments: ["run", "list", "-R", repo.slug, "--limit", "5", "--json", fields],
            environment: ["GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1"],
            timeout: 15
        )
    }
}
