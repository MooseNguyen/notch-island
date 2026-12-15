import Testing
@testable import NotchIslandKit

struct TimerAlertTests {
    @Test func skippingIsNotAnAlert() {
        var pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        pomodoro.start(now: date(0))
        pomodoro.skip(now: date(60))
        #expect(pomodoro.phase == .rest)
        // The break runs from the skip; nothing has finished by itself yet.
        #expect(pomodoro.tick(now: date(5 * 60)) == nil)
        #expect(pomodoro.tick(now: date(6 * 60)) == .breakEnded)
    }

    @Test func alertBeatsTheRunningTimer() {
        let alert = LiveActivity.timerAlert(.focusEnded)
        #expect(LiveActivityResolver.resolve([.pomodoro(isFocus: false, remaining: 300), alert]) == alert)
        #expect(LiveActivityResolver.resolve([alert, .capture(.text)]) == .capture(.text))
        #expect(alert.isWide)
        #expect(alert.slot != LiveActivity.pomodoro(isFocus: true, remaining: 0).slot)
    }

    @Test func alertText() {
        #expect(Pomodoro.Transition.focusEnded.message == "Break time")
        #expect(Pomodoro.Transition.breakEnded.message == "Back to focus")
    }

    @Test func soundSettingDefaultsOnAndPersists() {
        let defaults = freshDefaults()
        let settings = AppSettings(defaults: defaults)
        #expect(settings.timerSound)
        settings.timerSound = false
        #expect(AppSettings(defaults: defaults).timerSound == false)
    }
}
