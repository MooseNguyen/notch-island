import Testing
@testable import NotchIslandKit

struct EyeEventTests {
    func closed(_ activity: LiveActivity?, idle: Double = 0) -> FaceMood {
        FaceMood.resolve(isOpen: false, activity: activity, idleSeconds: idle)
    }

    func open(_ activity: LiveActivity?) -> FaceMood {
        FaceMood.resolve(isOpen: true, activity: activity, idleSeconds: 0)
    }

    @Test func eventsShowEvenWhenTheNotchIsOpen() {
        #expect(open(.capture(.screenshot)) == .surprised)
        #expect(open(.shared(count: 1)) == .wink)
        #expect(open(.downloaded(name: "a.zip")) == .wink)
        #expect(open(.timerAlert(.focusEnded)) == .celebrating)
        #expect(open(.timerAlert(.breakEnded)) == .determined)
        #expect(open(.batteryAlert(.macLow(percent: 10))) == .tired)
        #expect(open(.batteryAlert(.deviceLow(name: "Buds", percent: 15))) == .tired)
        #expect(open(.batteryAlert(.macFull)) == .charged)
        #expect(open(.power(charging: true, percent: 50)) == .charged)
        #expect(open(.meeting(title: "Standup", startsIn: 60)) == .alert)
    }

    @Test func unpluggingAndFarMeetingsAreCalm() {
        #expect(closed(.power(charging: false, percent: 50)) == .neutral)
        #expect(closed(.meeting(title: "Standup", startsIn: 600)) == .neutral)
        #expect(open(.meeting(title: "Standup", startsIn: 600)) == .neutral)
    }

    @Test func ambientMoodsOnlyWhileClosed() {
        #expect(closed(.pomodoro(isFocus: true, remaining: 60, paused: true)) == .waiting)
        #expect(closed(.pomodoro(isFocus: true, remaining: 60)) == .neutral)
        #expect(open(.pomodoro(isFocus: true, remaining: 60, paused: true)) == .neutral)
        #expect(closed(.nowPlaying(isPlaying: true)) == .grooving)
        #expect(open(.nowPlaying(isPlaying: true)) == .neutral)
    }

    @Test func musicKeepsTheFaceAwake() {
        #expect(closed(.nowPlaying(isPlaying: true), idle: 600) == .grooving)
        #expect(closed(nil, idle: 600) == .sleepy)
    }

    @Test func finishedDownloadIsTheFileWithoutThePartialExtension() {
        #expect(DownloadScan.finishedName(for: "movie.mp4.crdownload", in: ["movie.mp4", "x"]) == "movie.mp4")
        #expect(DownloadScan.finishedName(for: "movie.mp4.crdownload", in: ["x"]) == nil)
    }
}
