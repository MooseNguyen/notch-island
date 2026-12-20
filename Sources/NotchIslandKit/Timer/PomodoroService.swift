import AppKit
import Combine
import Observation
import os

/// Runs the Pomodoro clock while active and mirrors it in the notch wings.
@Observable
final class PomodoroService {
    private(set) var state: Pomodoro
    private(set) var now = Date()
    /// Completed focus sessions per day, saved to disk.
    private(set) var history: FocusHistory

    private let activities: LiveActivityCenter
    private let settings: AppSettings
    /// The system sound played when a phase runs out.
    static let alertSound = "Glass"
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var settingsObservers: Set<AnyCancellable> = []
    private let historyStore: FocusHistoryStore

    init(settings: AppSettings, activities: LiveActivityCenter, historyStore: FocusHistoryStore = .standard) {
        self.activities = activities
        self.settings = settings
        self.historyStore = historyStore
        history = historyStore.load()
        state = Pomodoro(focusMinutes: settings.focusMinutes, breakMinutes: settings.breakMinutes)
        // New durations apply from the next phase that starts.
        settings.$focusMinutes.sink { [weak self] in self?.state.focusMinutes = $0 }.store(in: &settingsObservers)
        settings.$breakMinutes.sink { [weak self] in self?.state.breakMinutes = $0 }.store(in: &settingsObservers)
    }

    var remaining: TimeInterval { state.remaining(now: now) }

    var today: FocusDay { history.day(of: now, calendar: .current) }

    func lastWeek() -> [FocusBar] { history.lastWeek(endingOn: now, calendar: .current) }

    func start() {
        now = Date()
        state.start(now: now)
        startTimer()
        publishActivity()
    }

    func startBreak() {
        now = Date()
        state.startBreak(now: now)
        startTimer()
        publishActivity()
    }

    /// Stops the timer and clears the session count.
    func reset() {
        state.reset()
        stopTimer()
        publishActivity()
    }

    var progress: Double { state.progress(now: now) }

    func stop() {
        state.stop()
        stopTimer()
        publishActivity()
    }

    func pause() {
        now = Date()
        state.pause(now: now)
        stopTimer()
        publishActivity()
    }

    func resume() {
        now = Date()
        state.resume(now: now)
        startTimer()
        publishActivity()
    }

    func skip() {
        now = Date()
        state.skip(now: now)
        if state.phase == .idle { stopTimer() } else { startTimer() }
        publishActivity()
    }

    private func startTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        timer?.tolerance = 0.1
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        tick(at: Date())
    }

    /// Internal so tests can move time forward.
    func tick(at date: Date) {
        now = date
        let focusLength = state.phaseDuration
        let focusEnd = state.endsAt
        let transition = state.tick(now: now)
        if state.phase == .idle { stopTimer() }
        publishActivity()
        guard let transition else { return }
        if transition == .focusEnded {
            recordFocus(minutes: Int((focusLength / 60).rounded()), endedAt: focusEnd ?? now)
        }
        announce(transition)
    }

    private func recordFocus(minutes: Int, endedAt: Date) {
        history.record(minutes: minutes, at: endedAt, calendar: .current)
        if !historyStore.save(history) {
            Logger(subsystem: "dev.notchisland.app", category: "pomodoro").error("Saving focus history failed")
        }
    }

    /// Tells the user a phase ran out: a wing on the notch and, if enabled, a sound.
    private func announce(_ transition: Pomodoro.Transition) {
        activities.post(.timerAlert(transition), duration: Pomodoro.Transition.displaySeconds)
        if settings.timerSound { NSSound(named: Self.alertSound)?.play() }
    }

    private func publishActivity() {
        activities.setQuiet(settings.quietFocus && state.phase == .focus && !state.isPaused)
        switch state.phase {
        case .idle:
            activities.clear(kindOf: .pomodoro(isFocus: true, remaining: 0))
        case .focus, .rest:
            activities.post(.pomodoro(isFocus: state.phase == .focus, remaining: remaining, paused: state.isPaused))
        }
    }
}
