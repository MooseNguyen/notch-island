import Foundation

/// How long a build will likely take: as long as the last pass of the same workflow.
enum CIEstimate {
    static func expected(for run: CIRun, among runs: [CIRun]) -> TimeInterval? {
        runs.filter { $0.slug == run.slug && $0.workflow == run.workflow && $0.state == .success && $0.id != run.id }
            .max { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }?
            .duration
    }
}

/// Where a running build stands against its estimate.
struct CIProgress: Equatable {
    /// The bar stops here when a build runs longer than expected, so it never looks done.
    static let longest = 0.95

    let elapsed: TimeInterval
    let expected: TimeInterval?

    init(run: CIRun, expected: TimeInterval?, now: Date) {
        elapsed = max(0, now.timeIntervalSince(run.startedAt ?? run.createdAt))
        self.expected = expected.flatMap { $0 > 0 ? $0 : nil }
    }

    var remaining: TimeInterval? {
        expected.map { max(0, $0 - elapsed) }
    }

    var fraction: Double? {
        expected.map { min(elapsed / $0, Self.longest) }
    }

    /// "2:10", or "1:02:05" past an hour.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let (hours, minutes, secs) = (total / 3_600, total / 60 % 60, total % 60)
        let twoDigits = { (value: Int) in value < 10 ? "0" + String(value) : String(value) }
        return hours > 0
            ? String(hours) + ":" + twoDigits(minutes) + ":" + twoDigits(secs)
            : String(minutes) + ":" + twoDigits(secs)
    }
}
