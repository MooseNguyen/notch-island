import Foundation

/// Collects activities from every feature and publishes the one the closed notch shows.
final class LiveActivityCenter: ObservableObject {
    @Published private(set) var current: LiveActivity?
    /// Running CI builds, also while something more important is `current`.
    @Published private(set) var runningBuilds = 0
    /// The latest copy or screenshot. The id tells two of the same kind in a row apart.
    @Published private(set) var lastCapture: Capture?

    struct Capture: Equatable {
        let id: Int
        let kind: CaptureKind
    }

    private var active: [Int: LiveActivity] = [:]
    private var expiries: [Int: DispatchWorkItem] = [:]

    /// Shows `activity`, replacing any of the same kind. With `duration`, it clears itself.
    func post(_ activity: LiveActivity, duration: TimeInterval? = nil) {
        let slot = activity.slot
        expiries[slot]?.cancel()
        expiries[slot] = nil
        active[slot] = activity
        if case .capture(let kind) = activity {
            lastCapture = Capture(id: (lastCapture?.id ?? 0) + 1, kind: kind)
        }
        if let duration {
            let work = DispatchWorkItem { [weak self] in self?.clear(slot: slot) }
            expiries[slot] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        }
        publish()
    }

    /// Removes the activity of the same kind as `example`.
    func clear(kindOf example: LiveActivity) {
        clear(slot: example.slot)
    }

    private func clear(slot: Int) {
        expiries[slot]?.cancel()
        expiries[slot] = nil
        active[slot] = nil
        publish()
    }

    private func publish() {
        let resolved = LiveActivityResolver.resolve(Array(active.values))
        if resolved != current { current = resolved }
        let builds = active.values.lazy.compactMap { activity -> Int? in
            if case .ciRunning(let count, _) = activity { return count }
            return nil
        }.first ?? 0
        if builds != runningBuilds { runningBuilds = builds }
    }
}
