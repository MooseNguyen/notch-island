import Foundation

/// A TCP port a process is listening on.
struct ListeningPort: Equatable, Identifiable {
    let pid: Int32
    let command: String
    let port: Int
    /// Owned by the current user, so it may be stopped.
    let isOwn: Bool
    /// Part of macOS or an installed app, not something you are developing.
    var isFromApp = false

    var id: String { "\(pid):\(port)" }

    /// Plain digits: SwiftUI's `Text("\(number)")` would group them by locale (":5.000").
    var portLabel: String { ":" + String(port) }
    var pidLabel: String { String(pid) }
}

/// Reads `lsof -nP -iTCP -sTCP:LISTEN -F pcun` output: one `p` (pid) line per process, then
/// its `c` (command), `u` (user id) and one `n` (address) line per socket.
enum LsofParser {
    static let command = Command(executable: "/usr/sbin/lsof", arguments: ["-nP", "-iTCP", "-sTCP:LISTEN", "-F", "pcun"], timeout: 5)

    static func parse(_ output: String, currentUser: UInt32) -> [ListeningPort] {
        var ports: [ListeningPort] = []
        var seen = Set<String>()
        var pid: Int32?
        var name = ""
        var uid: UInt32?
        for line in output.split(separator: "\n") {
            let field = line.first
            let value = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
            switch field {
            case "p":
                pid = Int32(value)
                name = ""
                uid = nil
            case "c":
                name = value
            case "u":
                uid = UInt32(value)
            case "n":
                // "*:3000", "127.0.0.1:3000", "[::1]:3000": the port follows the last colon.
                guard let pid, let colon = value.lastIndex(of: ":"),
                      let port = Int(value[value.index(after: colon)...]) else { continue }
                let item = ListeningPort(pid: pid, command: name, port: port, isOwn: uid == currentUser)
                if seen.insert(item.id).inserted { ports.append(item) }
            default:
                continue
            }
        }
        return ports.sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }
    }
}

struct RepoStatus: Equatable {
    /// nil when HEAD is detached.
    let branch: String?
    let hasUpstream: Bool
    /// Commits not pushed / not pulled yet.
    let ahead: Int
    let behind: Int
    /// Changed, staged and untracked files, those in conflict included.
    let changedFiles: Int
    /// Files an unfinished merge, rebase or the like left in conflict.
    var conflictedFiles = 0

    /// What the colour of the branch's name says, the most pressing first.
    enum BranchState: Equatable {
        case conflicted, behind, upToDate
    }

    /// Both sides have commits the other lacks, so a pull can't just move forward.
    var hasDiverged: Bool { ahead > 0 && behind > 0 }

    var branchState: BranchState {
        if conflictedFiles > 0 { return .conflicted }
        return behind > 0 ? .behind : .upToDate
    }
}

struct LastCommit: Equatable {
    let subject: String
    let date: Date
}

/// Reads `git status --porcelain=v2 --branch` and `git log -1 --format=%ct%x00%s`.
enum GitStatusParser {
    static func parse(_ output: String) -> RepoStatus? {
        var branch: String?
        var sawBranch = false
        var hasUpstream = false
        var ahead = 0, behind = 0, changed = 0, conflicted = 0
        for line in output.split(separator: "\n") {
            if line.hasPrefix("# branch.head ") {
                sawBranch = true
                let head = String(line.dropFirst("# branch.head ".count))
                branch = head == "(detached)" ? nil : head
            } else if line.hasPrefix("# branch.upstream ") {
                hasUpstream = true
            } else if line.hasPrefix("# branch.ab ") {
                let parts = line.split(separator: " ")
                if parts.count == 4 {
                    ahead = Int(parts[2].dropFirst()) ?? 0
                    behind = Int(parts[3].dropFirst()) ?? 0
                }
            } else if let kind = line.first, "12u?".contains(kind) {
                changed += 1
                if kind == "u" { conflicted += 1 }
            }
        }
        guard sawBranch else { return nil }
        return RepoStatus(branch: branch, hasUpstream: hasUpstream, ahead: ahead, behind: behind, changedFiles: changed, conflictedFiles: conflicted)
    }

    static func parseLastCommit(_ output: String) -> LastCommit? {
        let line = output.trimmingCharacters(in: .newlines)
        let parts = line.split(separator: "\u{0}", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let seconds = TimeInterval(parts[0]) else { return nil }
        return LastCommit(subject: String(parts[1]), date: Date(timeIntervalSince1970: seconds))
    }
}

/// Finds git repositories directly inside the Dev folders, most recently changed first.
enum RepoScanner {
    /// For all folders together, so more folders don't mean more `git` and `gh` calls.
    static let limit = 8

    static func repos(in root: URL) -> [URL] {
        repos(in: [root])
    }

    static func repos(in roots: [URL]) -> [URL] {
        let fileManager = FileManager.default
        var seen = Set<String>()
        var repos: [(url: URL, changed: Date)] = []
        for root in roots {
            guard let children = try? fileManager.contentsOfDirectory(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ) else { continue }
            for folder in children {
                let git = folder.appendingPathComponent(".git")
                guard fileManager.fileExists(atPath: git.path),
                      seen.insert(folder.standardizedFileURL.path).inserted else { continue }
                repos.append((folder, lastChange(of: git)))
            }
        }
        return repos.sorted { $0.changed > $1.changed }.prefix(limit).map(\.url)
    }

    /// The index changes on every stage, commit and checkout, so it tracks recent work.
    private static func lastChange(of git: URL) -> Date {
        let candidates = ["index", "HEAD", ""].map { git.appendingPathComponent($0).path }
        for path in candidates {
            if let date = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date {
                return date
            }
        }
        return .distantPast
    }
}

/// Two taps to stop a process: the first arms the row, a second within `window` confirms.
struct StopConfirmation {
    static let window: TimeInterval = 3

    private var armed: (id: String, at: Date)?

    func isArmed(_ id: String, now: Date) -> Bool {
        guard let armed else { return false }
        return armed.id == id && now.timeIntervalSince(armed.at) <= Self.window
    }

    /// Returns true when this tap confirms the stop.
    mutating func tap(_ id: String, now: Date) -> Bool {
        if isArmed(id, now: now) {
            armed = nil
            return true
        }
        armed = (id, now)
        return false
    }
}

enum InstalledPrograms {
    /// Whether the program at `path` came with macOS or an app, judged by where it lives.
    /// `~/Library` is where apps keep helpers they download, such as Claude's.
    static func contains(_ path: String, home: String) -> Bool {
        ["/System/", "/usr/libexec/", "/usr/sbin/", "/Applications/", home + "/Applications/", home + "/Library/"].contains { path.hasPrefix($0) }
    }
}

enum PortStopper {
    /// Checked right before stopping, in case the process exited and its pid was reused.
    static func isStillListening(_ target: ListeningPort, in current: [ListeningPort]) -> Bool {
        current.contains { $0.pid == target.pid && $0.port == target.port }
    }
}

/// Editing the list of Dev folders.
enum DevFolders {
    static func adding(_ path: String, to folders: [String]) -> [String] {
        let path = normalized(path)
        return folders.map(normalized).contains(path) ? folders : folders + [path]
    }

    /// The last folder stays: the Dev tab always scans somewhere.
    static func removing(_ path: String, from folders: [String]) -> [String] {
        let remaining = folders.filter { $0 != path }
        return remaining.isEmpty ? folders : remaining
    }

    private static func normalized(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
    }
}

/// Row names for repositories: the folder name, plus its parent when two share a name.
enum RepoLabels {
    static func labels(for repos: [URL]) -> [URL: String] {
        let counts = Dictionary(grouping: repos, by: \.lastPathComponent).mapValues(\.count)
        var labels: [URL: String] = [:]
        for repo in repos {
            let name = repo.lastPathComponent
            labels[repo] = counts[name, default: 0] > 1
                ? name + " · " + repo.deletingLastPathComponent().lastPathComponent
                : name
        }
        return labels
    }
}
