import Foundation

/// A terminal command that ended after running long enough to be worth telling.
struct FinishedCommand: Equatable {
    let program: String
    let duration: TimeInterval
    let host: TerminalHost
}

/// Remembers when the commands running in terminals started, to say how long one took.
struct CommandWatch {
    /// Shorter commands end before you have looked away.
    static let minimumDuration: TimeInterval = 30
    static let noticeSeconds: TimeInterval = 5

    private struct Entry {
        let program: String
        let host: TerminalHost
        let startedAt: Date
    }

    private var running: [Int32: Entry] = [:]

    /// Adds the commands not known yet and returns their processes. A known one that is missing
    /// from `jobs` stays: it may only be suspended. Commands outside any app's window (tmux) are
    /// left out, as there is no telling whether you are looking at them.
    mutating func follow(_ jobs: [TerminalJob], now: Date) -> [Int32] {
        jobs.compactMap { job in
            guard running[job.pid] == nil, let host = job.host else { return nil }
            running[job.pid] = Entry(program: job.program, host: host, startedAt: now.addingTimeInterval(-TimeInterval(job.seconds)))
            return job.pid
        }
    }

    /// Forgets the process that ended; nil when it ran too briefly to mention.
    mutating func finished(_ pid: Int32, now: Date) -> FinishedCommand? {
        guard let entry = running.removeValue(forKey: pid) else { return nil }
        let duration = now.timeIntervalSince(entry.startedAt)
        guard duration >= Self.minimumDuration else { return nil }
        return FinishedCommand(program: entry.program, duration: duration, host: entry.host)
    }
}
