import Foundation

/// How much was kept back during a focus phase, for the summary after it.
struct MissedNews: Equatable {
    var failed = 0
    var done = 0
    /// Review requests and a new version.
    var other = 0

    /// Long enough to outlast the "Break time" wing, which is shown first.
    static let displaySeconds: TimeInterval = 12

    var total: Int { failed + done + other }

    /// "2 failed, 3 done, 1 other", for VoiceOver.
    var spoken: String {
        [(failed, "failed"), (done, "done"), (other, "other")]
            .filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)" }
            .joined(separator: ", ")
    }
}

/// Collects the news that can wait while the user focuses.
struct HeldNews {
    /// By id, so a build or session that finishes twice counts once.
    private(set) var finished = FinishedWork()
    private var failed = 0
    private var ended = 0
    private var other = 0
    private var posts = 0
    private var latest: LiveActivity?

    /// What to show once the focus is over: the news itself if there was only one, else a summary.
    var activity: LiveActivity? {
        let missed = MissedNews(failed: failed, done: finished.builds.count + finished.sessions.count + ended, other: other)
        return posts == 1 || missed.total == 1 ? latest : missed.total > 0 ? .missed(missed) : nil
    }

    mutating func add(_ activity: LiveActivity, finished work: FinishedWork = FinishedWork()) {
        posts += 1
        latest = activity
        finished.add(work)
        switch activity {
        case .ciFailed(_, let count): failed += count
        // Its count includes the commands just before it, which were added already.
        case .commandDone, .downloaded: ended += 1
        case .reviewRequested(_, let count): other += count
        case .update: other += 1
        default: break
        }
    }
}
