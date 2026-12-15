import Testing
@testable import NotchIslandKit

struct TimerPauseTests {
    func running() -> Pomodoro {
        var pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        pomodoro.start(now: unixDate(0))
        return pomodoro
    }

    @Test func pauseFreezesTheRemainingTime() {
        var pomodoro = running()
        pomodoro.pause(now: unixDate(60))
        #expect(pomodoro.isPaused)
        #expect(pomodoro.remaining(now: unixDate(60)) == 24 * 60)
        #expect(pomodoro.remaining(now: unixDate(3_600)) == 24 * 60)
        #expect(pomodoro.tick(now: unixDate(3_600)) == nil)
        #expect(pomodoro.phase == .focus)
    }

    @Test func resumeContinuesFromWhereItStopped() {
        var pomodoro = running()
        pomodoro.pause(now: unixDate(60))
        pomodoro.resume(now: unixDate(1_000))
        #expect(!pomodoro.isPaused)
        #expect(pomodoro.remaining(now: unixDate(1_000)) == 24 * 60)
        #expect(pomodoro.tick(now: unixDate(1_000 + 24 * 60)) == .focusEnded)
    }

    @Test func progressHoldsWhilePaused() {
        var pomodoro = running()
        pomodoro.pause(now: unixDate(750))
        #expect(pomodoro.progress(now: unixDate(5_000)) == 0.5)
    }

    @Test func idleCannotPauseAndStopClearsThePause() {
        var idle = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        idle.pause(now: unixDate(0))
        #expect(!idle.isPaused)

        var pomodoro = running()
        pomodoro.pause(now: unixDate(60))
        pomodoro.stop()
        #expect(!pomodoro.isPaused)
        pomodoro.start(now: unixDate(100))
        #expect(pomodoro.remaining(now: unixDate(100)) == 25 * 60)
    }

    @Test func skipWhilePausedStartsARunningBreak() {
        var pomodoro = running()
        pomodoro.pause(now: unixDate(60))
        pomodoro.skip(now: unixDate(100))
        #expect(pomodoro.phase == .rest)
        #expect(!pomodoro.isPaused)
        #expect(pomodoro.remaining(now: unixDate(160)) == 4 * 60)
    }

    @Test func wingKnowsItIsPaused() {
        #expect(LiveActivity.pomodoro(isFocus: true, remaining: 60, paused: true) != .pomodoro(isFocus: true, remaining: 60))
    }
}
