import AppKit
import Combine

/// Runs the Pomodoro clock while active and mirrors it in the notch wings.
final class PomodoroService: ObservableObject {
    @Published private(set) var state: Pomodoro
    @Published private(set) var now = Date()

    private let activities: LiveActivityCenter
    private let settings: AppSettings
    /// The system sound played when a phase runs out.
    static let alertSound = "Glass"
    private var timer: Timer?
    private var settingsObservers: Set<AnyCancellable> = []

    init(settings: AppSettings, activities: LiveActivityCenter) {
        self.activities = activities
        self.settings = settings
        state = Pomodoro(focusMinutes: settings.focusMinutes, breakMinutes: settings.breakMinutes)
        // New durations apply from the next phase that starts.
        settings.$focusMinutes.sink { [weak self] in self?.state.focusMinutes = $0 }.store(in: &settingsObservers)
        settings.$breakMinutes.sink { [weak self] in self?.state.breakMinutes = $0 }.store(in: &settingsObservers)
    }

    var remaining: TimeInterval { state.remaining(now: now) }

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
        now = Date()
        let transition = state.tick(now: now)
        if state.phase == .idle { stopTimer() }
        publishActivity()
        if let transition { announce(transition) }
    }

    /// Tells the user a phase ran out: a wing on the notch and, if enabled, a sound.
    private func announce(_ transition: Pomodoro.Transition) {
        activities.post(.timerAlert(transition), duration: Pomodoro.Transition.displaySeconds)
        if settings.timerSound { NSSound(named: Self.alertSound)?.play() }
    }

    private func publishActivity() {
        switch state.phase {
        case .idle:
            activities.clear(kindOf: .pomodoro(isFocus: true, remaining: 0))
        case .focus, .rest:
            activities.post(.pomodoro(isFocus: state.phase == .focus, remaining: remaining, paused: state.isPaused))
        }
    }
}
