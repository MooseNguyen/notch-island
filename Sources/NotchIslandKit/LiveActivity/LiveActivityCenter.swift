import Foundation
import Observation

/// Collects activities from every feature and publishes the one the closed notch shows.
@Observable
final class LiveActivityCenter {
    private(set) var current: LiveActivity?
    /// Running CI builds, also while something more important is `current`.
    private(set) var runningBuilds = 0
    /// The latest copy or screenshot. The id tells two of the same kind in a row apart.
    private(set) var lastCapture: Capture?

    /// The latest reason to run a light around the notch.
    private(set) var edgeLight: EdgeLight?
    /// What finished since the notch was last opened.
    private(set) var finished = FinishedWork()

    struct EdgeLight: Equatable {
        enum Cause: Equatable {
            case capture(CaptureKind), success
        }

        let id: Int
        let cause: Cause
    }

    struct Capture: Equatable {
        let id: Int
        let kind: CaptureKind
    }

    /// The news kept back while the user focuses; nil the rest of the time.
    @ObservationIgnored private var held: HeldNews?
    var isQuiet: Bool { held != nil }

    @ObservationIgnored private var active: [Int: LiveActivity] = [:]
    @ObservationIgnored private var expiries: [Int: DispatchWorkItem] = [:]

    /// Shows `activity`, replacing any of the same kind. With `duration`, it clears itself.
    func post(_ activity: LiveActivity, duration: TimeInterval? = nil) {
        if activity.canWait, held != nil {
            held?.add(activity)
            return
        }
        let slot = activity.slot
        expiries[slot]?.cancel()
        expiries[slot] = nil
        active[slot] = activity
        if case .capture(let kind) = activity {
            lastCapture = Capture(id: (lastCapture?.id ?? 0) + 1, kind: kind)
            light(.capture(kind))
        }
        if let duration {
            let work = DispatchWorkItem { [weak self] in self?.clear(slot: slot) }
            expiries[slot] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        }
        publish()
    }

    /// Cheers for finished work and remembers it until the notch is opened.
    func post(finished work: FinishedWork, as activity: LiveActivity, duration: TimeInterval) {
        if held != nil {
            held?.add(activity, finished: work)
            return
        }
        finished.add(work)
        post(activity, duration: duration)
        // Not when something more important shows, such as a failure at the same moment.
        if current == activity { light(.success) }
    }

    /// Keeps news that can wait back while `quiet`, then tells it in one go.
    func setQuiet(_ quiet: Bool) {
        guard quiet != isQuiet else { return }
        guard let news = held else {
            held = HeldNews()
            return
        }
        held = nil
        if news.finished != FinishedWork() { finished.add(news.finished) }
        if let activity = news.activity { post(activity, duration: MissedNews.displaySeconds) }
    }

    /// The notch was looked at, or (`keeping` one kind) the other kind is no longer watched.
    func clearFinished(keeping kept: FinishedWork = FinishedWork()) {
        if finished != kept { finished = kept }
    }

    private func light(_ cause: EdgeLight.Cause) {
        edgeLight = EdgeLight(id: (edgeLight?.id ?? 0) + 1, cause: cause)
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
