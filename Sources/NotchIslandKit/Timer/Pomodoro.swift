import Foundation

/// Pomodoro state machine: idle → focus → rest → idle. Time is passed in, so it is testable.
struct Pomodoro {
    enum Phase: Hashable { case idle, focus, rest }

    /// A phase that ran out on its own (not stopped or skipped).
    enum Transition: Equatable {
        case focusEnded, breakEnded

        var message: String {
            switch self {
            case .focusEnded: return "Break time"
            case .breakEnded: return "Back to focus"
            }
        }
    }

    var focusMinutes: Int
    var breakMinutes: Int
    private(set) var phase: Phase = .idle
    private(set) var endsAt: Date?
    private(set) var completedFocusSessions = 0
    /// Length of the running phase, kept so a settings change mid-phase doesn't skew progress.
    private(set) var phaseDuration: TimeInterval = 0
    /// Time left when paused; nil while running or idle.
    private(set) var pausedRemaining: TimeInterval?

    var isPaused: Bool { pausedRemaining != nil }

    static let sessionsPerCycle = 4

    init(focusMinutes: Int, breakMinutes: Int) {
        self.focusMinutes = focusMinutes
        self.breakMinutes = breakMinutes
    }

    mutating func start(now: Date) {
        pausedRemaining = nil
        phase = .focus
        phaseDuration = TimeInterval(focusMinutes * 60)
        endsAt = now.addingTimeInterval(phaseDuration)
    }

    /// Starts a break without a focus session before it.
    mutating func startBreak(now: Date) {
        beginRest(from: now)
    }

    mutating func stop() {
        phase = .idle
        endsAt = nil
        pausedRemaining = nil
    }

    /// Freezes the running phase; `tick` does nothing until `resume`.
    mutating func pause(now: Date) {
        guard phase != .idle, !isPaused else { return }
        pausedRemaining = remaining(now: now)
        endsAt = nil
    }

    mutating func resume(now: Date) {
        guard let pausedRemaining else { return }
        endsAt = now.addingTimeInterval(pausedRemaining)
        self.pausedRemaining = nil
    }

    /// Back to idle with the session count cleared.
    mutating func reset() {
        stop()
        completedFocusSessions = 0
    }

    /// Ends the current phase early without counting it as completed.
    mutating func skip(now: Date) {
        switch phase {
        case .idle: break
        case .focus: beginRest(from: now)
        case .rest: stop()
        }
    }

    /// Fraction of the running phase already elapsed, 0 when idle.
    func progress(now: Date) -> Double {
        guard phase != .idle, phaseDuration > 0 else { return 0 }
        return min(1, max(0, 1 - remaining(now: now) / phaseDuration))
    }

    /// How many of the four session dots are filled: a full set after every fourth session.
    static func filledDots(completed: Int) -> Int {
        completed == 0 ? 0 : (completed - 1) % sessionsPerCycle + 1
    }

    func remaining(now: Date) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let endsAt else { return 0 }
        return max(0, endsAt.timeIntervalSince(now))
    }

    /// Advances the phase once its time is up and says which phase ended, or nil.
    mutating func tick(now: Date) -> Transition? {
        guard let endsAt, now >= endsAt else { return nil }
        switch phase {
        case .idle:
            return nil
        case .focus:
            completedFocusSessions += 1
            // The break is measured from when focus ended, even if this tick is late.
            beginRest(from: endsAt)
            return .focusEnded
        case .rest:
            stop()
            return .breakEnded
        }
    }

    private mutating func beginRest(from start: Date) {
        pausedRemaining = nil
        phase = .rest
        phaseDuration = TimeInterval(breakMinutes * 60)
        endsAt = start.addingTimeInterval(phaseDuration)
    }
}
