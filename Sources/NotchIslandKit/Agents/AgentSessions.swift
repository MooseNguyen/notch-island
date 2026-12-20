import Foundation

/// A Claude Code session: one that is open now, or a recent chat of the Claude app.
struct AgentSession: Equatable, Identifiable {
    enum State: Equatable {
        case idle, running
        /// Stopped until the user answers a question or a permission request.
        case waiting
    }

    /// The Claude app's id (`local_…`) when it has one, else Claude Code's own.
    let id: String
    let title: String
    let project: String
    let state: State
    /// When the status last changed, or the last activity of a recent chat.
    let since: Date
    /// Opens the chat in the Claude app; nil for a session started in a terminal.
    let link: URL?

    var isRunning: Bool { state == .running }
    var isWaiting: Bool { state == .waiting }
}

/// One file of `~/.claude/sessions`: a Claude Code process and what it is doing. The files are
/// internal to Claude Code, so everything but the ids is optional.
struct LiveSessionRecord: Decodable, Equatable {
    let pid: Int32
    let sessionId: String
    var hostSessionId: String?
    var cwd: String?
    var name: String?
    var status: String?
    /// Milliseconds since 1970.
    var startedAt: Double?
    var statusUpdatedAt: Double?

    static func parse(_ data: Data) -> LiveSessionRecord? {
        guard let record = try? JSONDecoder().decode(LiveSessionRecord.self, from: data), record.pid > 0 else { return nil }
        return record
    }

    /// The Claude app's id for the chat when it has one.
    var chatID: String { hostSessionId ?? sessionId }
    var isBusy: Bool { status == "busy" }

    private var state: AgentSession.State {
        switch status {
        case "busy": return .running
        case "waiting": return .waiting
        default: return .idle
        }
    }

    var session: AgentSession {
        let project = AgentProject.name(cwd: cwd)
        return AgentSession(
            id: chatID,
            title: AgentProject.title(name, fallback: project),
            project: project,
            state: state,
            since: Date(timeIntervalSince1970: (statusUpdatedAt ?? startedAt ?? 0) / 1000),
            link: hostSessionId.flatMap(ClaudeLink.chat)
        )
    }
}

/// One `local_….json` of the Claude app: a chat in its Code tab. Only these fields are kept.
struct StoredChatRecord: Decodable, Equatable {
    let sessionId: String
    var title: String?
    var cwd: String?
    var lastActivityAt: Double?
    var isArchived: Bool?

    static func parse(_ data: Data) -> StoredChatRecord? {
        try? JSONDecoder().decode(StoredChatRecord.self, from: data)
    }

    var session: AgentSession {
        let project = AgentProject.name(cwd: cwd)
        return AgentSession(
            id: sessionId,
            title: AgentProject.title(title, fallback: project),
            project: project,
            state: .idle,
            since: Date(timeIntervalSince1970: (lastActivityAt ?? 0) / 1000),
            link: ClaudeLink.chat(sessionId)
        )
    }
}

enum AgentProject {
    private static let worktrees = "/.claude/worktrees/"

    /// The folder's name; for one of Claude's worktrees, the repository it belongs to.
    static func name(cwd: String?) -> String {
        guard let cwd, !cwd.isEmpty else { return "Unknown folder" }
        let root = cwd.range(of: worktrees).map { String(cwd[..<$0.lowerBound]) } ?? cwd
        return (root as NSString).lastPathComponent
    }

    static func title(_ title: String?, fallback: String) -> String {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? fallback : trimmed
    }
}

enum ClaudeLink {
    /// The id comes from a file, so only the shape the Claude app uses becomes a link.
    static func chat(_ id: String) -> URL? {
        guard id.range(of: "^local_[A-Za-z0-9-]{1,64}\\z", options: .regularExpression) != nil else { return nil }
        return URL(string: "claude://code/continue?session=" + id)
    }
}

enum AgentLists {
    static let recentLimit = 20

    /// Sessions waiting for the user first, then running ones, each the longest on top; then
    /// idle ones, the latest first.
    static func live(_ records: [LiveSessionRecord]) -> [AgentSession] {
        let sessions = newest(records).map(\.session)
        let waiting = sessions.filter(\.isWaiting).sorted { $0.since < $1.since }
        let running = sessions.filter(\.isRunning).sorted { $0.since < $1.since }
        return waiting + running + sessions.filter { $0.state == .idle }
    }

    /// One record per chat, the latest first. A resumed chat can leave an older process behind;
    /// the newest status is the true one.
    static func newest(_ records: [LiveSessionRecord]) -> [LiveSessionRecord] {
        var seen = Set<String>()
        return records
            .sorted { ($0.statusUpdatedAt ?? 0) > ($1.statusUpdatedAt ?? 0) }
            .filter { seen.insert($0.chatID).inserted }
    }

    /// Chats that are neither archived nor open now, the latest first.
    static func recent(_ records: [StoredChatRecord], live: [AgentSession]) -> [AgentSession] {
        let open = Set(live.map(\.id))
        let chats = records
            .filter { $0.isArchived != true && !open.contains($0.sessionId) }
            .map(\.session)
            .sorted { $0.since > $1.since }
        return Array(chats.prefix(recentLimit))
    }
}

/// Picks out sessions that stopped working, or started waiting for the user, since the last look.
struct AgentWatch {
    static let doneSeconds: TimeInterval = 4
    static let waitingSeconds: TimeInterval = 5
    /// How long a question may go unanswered before the one reminder.
    static let reminderDelay: TimeInterval = 120

    private var working: Set<String> = []
    /// Nil before the first look, whose sessions are not news.
    private var waiting: Set<String>?

    /// Only a session seen busy and then idle counts: one that was closed or crashed, or that is
    /// in any other state, doesn't. Claude Code doesn't say whether the work succeeded, only that
    /// it is no longer busy.
    mutating func newlyDone(in records: [LiveSessionRecord]) -> Set<String> {
        let chats = AgentLists.newest(records)
        let done = working.intersection(chats.filter { $0.status == "idle" }.map(\.chatID))
        working = working.intersection(chats.map(\.chatID)).subtracting(done)
            .union(chats.filter(\.isBusy).map(\.chatID))
        return done
    }

    /// Each wait is reported once, until the session stops waiting.
    mutating func newlyWaiting(in sessions: [AgentSession]) -> Set<String> {
        let now = Set(sessions.filter(\.isWaiting).map(\.id))
        defer { waiting = now }
        guard let waiting else { return [] }
        return now.subtracting(waiting)
    }
}
