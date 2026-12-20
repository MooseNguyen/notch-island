import Testing
@testable import NotchIslandKit

struct QuietActivityTests {
    private let center = LiveActivityCenter()

    @Test func newsWaitsAndComesBackAsOneSummary() {
        center.setQuiet(true)
        center.post(.ciFailed(repo: "app", count: 2), duration: 60)
        center.post(finished: FinishedWork(sessions: ["a"]), as: .agentsDone(count: 1), duration: 60)
        // The same session again counts once; a command's own count already includes earlier ones.
        center.post(finished: FinishedWork(sessions: ["a"]), as: .agentsDone(count: 1), duration: 60)
        center.post(.commandDone(program: "make", duration: 40), duration: 60)
        center.post(.commandDone(program: "npm", duration: 50, count: 2), duration: 60)
        center.post(.reviewRequested(repo: "app", count: 1), duration: 60)
        #expect(center.current == nil)
        #expect(center.edgeLight == nil)
        #expect(center.finished == FinishedWork())

        center.setQuiet(false)
        #expect(center.current == .missed(MissedNews(failed: 2, done: 3, other: 1)))
        #expect(center.finished.sessions == ["a"])
    }

    @Test func whatCannotWaitStillShows() {
        center.setQuiet(true)
        for activity in [LiveActivity.agentsWaiting(count: 1), .meeting(title: "Standup", startsIn: 60), .batteryAlert(.macLow(percent: 10)), .capture(.text), .inUse(.camera)] {
            center.post(activity)
            #expect(center.current == activity)
            center.clear(kindOf: activity)
        }
    }

    @Test func theSummaryNeverHidesASessionThatNeedsAnAnswer() {
        let waiting = LiveActivity.agentsWaiting(count: 1)
        #expect(LiveActivityResolver.resolve([.missed(MissedNews(done: 2)), waiting]) == waiting)
    }

    @Test func aSinglePieceOfNewsIsShownAsItself() {
        center.setQuiet(true)
        center.post(.ciFailed(repo: "app", count: 1), duration: 60)
        center.setQuiet(false)
        #expect(center.current == .ciFailed(repo: "app", count: 1))
    }

    @Test func nothingMissedSaysNothingAndNewsIsToldOnce() {
        center.setQuiet(true)
        center.setQuiet(false)
        #expect(center.current == nil)
        center.setQuiet(true)
        center.post(.update(version: "2.0"), duration: 60)
        center.setQuiet(false)
        center.clear(kindOf: .update(version: ""))
        center.setQuiet(true)
        center.setQuiet(false)
        #expect(center.current == nil)
    }
}

struct QuietPomodoroTests {
    private let settings = AppSettings(defaults: freshDefaults())
    private let center = LiveActivityCenter()

    private func makeService() -> PomodoroService {
        PomodoroService(settings: settings, activities: center, historyStore: FocusHistoryStore(file: makeTemporaryDirectory().appendingPathComponent("focus.json")))
    }

    @Test func onlyARunningFocusPhaseIsQuiet() {
        let service = makeService()
        #expect(!center.isQuiet)
        service.start()
        #expect(center.isQuiet)
        service.pause()
        #expect(!center.isQuiet)
        service.resume()
        #expect(center.isQuiet)
        service.skip()
        #expect(!center.isQuiet)
        service.start()
        service.stop()
        #expect(!center.isQuiet)
    }

    @Test func theSettingTurnsItOff() {
        settings.quietFocus = false
        let service = makeService()
        service.start()
        #expect(!center.isQuiet)
        service.stop()
    }
}
