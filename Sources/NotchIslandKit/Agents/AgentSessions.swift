import Foundation

/// A Claude Code session: one that is open now, or a recent chat of the Claude app.
struct AgentSession: Equatable, Identifiable {
    /// The Claude app's id (`local_…`) when it has one, else Claude Code's own.
    let id: String
    let title: String
    let project: String
    let isRunning: Bool
    /// When the status last changed, or the last activity of a recent chat.
    let since: Date
    /// Opens the chat in the Claude app; nil for a session started in a terminal.
    let link: URL?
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

    var session: AgentSession {
        let project = AgentProject.name(cwd: cwd)
        return AgentSession(
            id: hostSessionId ?? sessionId,
            title: AgentProject.title(name, fallback: project),
            project: project,
            isRunning: status == "busy",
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
            isRunning: false,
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

    /// Running sessions first, the longest running on top; then idle ones, the latest first.
    static func live(_ records: [LiveSessionRecord]) -> [AgentSession] {
        var seen = Set<String>()
        // A resumed chat can leave an older process behind; the newest status is the true one.
        let sessions = records
            .sorted { ($0.statusUpdatedAt ?? 0) > ($1.statusUpdatedAt ?? 0) }
            .map(\.session)
            .filter { seen.insert($0.id).inserted }
        let running = sessions.filter(\.isRunning).sorted { $0.since < $1.since }
        return running + sessions.filter { !$0.isRunning }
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
