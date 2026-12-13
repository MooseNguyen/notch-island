import Foundation

/// Pomodoro state machine: idle → focus → rest → idle. Time is passed in, so it is testable.
struct Pomodoro {
    enum Phase: Hashable { case idle, focus, rest }

    var focusMinutes: Int
    var breakMinutes: Int
    private(set) var phase: Phase = .idle
    private(set) var endsAt: Date?
    private(set) var completedFocusSessions = 0
    /// Length of the running phase, kept so a settings change mid-phase doesn't skew progress.
    private(set) var phaseDuration: TimeInterval = 0

    static let sessionsPerCycle = 4

    init(focusMinutes: Int, breakMinutes: Int) {
        self.focusMinutes = focusMinutes
        self.breakMinutes = breakMinutes
    }

    mutating func start(now: Date) {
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
        guard let endsAt else { return 0 }
        return max(0, endsAt.timeIntervalSince(now))
    }

    /// Advances the phase once its time is up. Returns true when the phase changed.
    mutating func tick(now: Date) -> Bool {
        guard let endsAt, now >= endsAt else { return false }
        switch phase {
        case .idle:
            return false
        case .focus:
            completedFocusSessions += 1
            // The break is measured from when focus ended, even if this tick is late.
            beginRest(from: endsAt)
        case .rest:
            stop()
        }
        return true
    }

    private mutating func beginRest(from start: Date) {
        phase = .rest
        phaseDuration = TimeInterval(breakMinutes * 60)
        endsAt = start.addingTimeInterval(phaseDuration)
    }
}
