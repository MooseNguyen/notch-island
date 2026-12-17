import CoreGraphics
import Testing
@testable import NotchIslandKit

private func run(_ id: Int, _ state: CIRunState, repo: String = "app", at seconds: Double = 0) -> CIRun {
    CIRun(id: id, repo: repo, slug: "o/" + repo, workflow: "CI", branch: "main", title: "t", state: state,
          createdAt: unixDate(seconds), url: githubURL(id))
}

struct CIPollingTests {
    @Test func pollsFastWhileARunIsGoing() {
        #expect(CIPolling.interval(hasRunning: true, visible: false) == 20)
        #expect(CIPolling.interval(hasRunning: true, visible: true) == 20)
    }

    @Test func pollsEvery30SecondsWhileTheCardIsOpen() {
        #expect(CIPolling.interval(hasRunning: false, visible: true) == 30)
    }

    @Test func pollsEveryTwoMinutesInTheBackground() {
        #expect(CIPolling.interval(hasRunning: false, visible: false) == 120)
    }

    @Test func betweenFullLooksOnlyBuildingRepositoriesAreAsked() {
        let all = ["o/a", "o/b", "o/c"]
        #expect(CIPolling.repositoriesToAsk(all, building: ["o/b"], sinceFullLook: 20, visible: false) == ["o/b"])
        #expect(CIPolling.repositoriesToAsk(all, building: ["o/b"], sinceFullLook: 119, visible: false) == ["o/b"])
        #expect(CIPolling.repositoriesToAsk(all, building: ["o/b"], sinceFullLook: 120, visible: false) == all)
        #expect(CIPolling.repositoriesToAsk(all, building: ["o/b"], sinceFullLook: 30, visible: true) == all)
    }

    @Test func withNothingBuildingEveryLookIsFull() {
        #expect(CIPolling.repositoriesToAsk(["o/a", "o/b"], building: [], sinceFullLook: 5, visible: false) == ["o/a", "o/b"])
    }

    @Test func backgroundWatchingCanBeTurnedOff() {
        #expect(CIPolling.shouldPoll(watchInBackground: true, visible: false, screensAsleep: false))
        #expect(!CIPolling.shouldPoll(watchInBackground: false, visible: false, screensAsleep: false))
        #expect(CIPolling.shouldPoll(watchInBackground: false, visible: true, screensAsleep: false))
    }

    @Test func neverPollsWhileTheScreensSleepOrAreLocked() {
        #expect(!CIPolling.shouldPoll(watchInBackground: true, visible: false, screensAsleep: true))
        #expect(!CIPolling.shouldPoll(watchInBackground: true, visible: true, screensAsleep: true))
    }

    @Test func watchesInTheBackgroundByDefault() {
        let defaults = freshDefaults()
        #expect(AppSettings(defaults: defaults).ciWatchInBackground)
        AppSettings(defaults: defaults).ciWatchInBackground = false
        #expect(!AppSettings(defaults: defaults).ciWatchInBackground)
    }
}

struct CIRunWatchTests {
    @Test func failuresAlreadyThereAtTheFirstLookAreNotAnnounced() {
        var watch = CIRunWatch()
        #expect(watch.newResults(in: [run(1, .failure), run(2, .running)]).failed.isEmpty)
    }

    @Test func aRunThatWasRunningAndFailedIsAnnouncedOnce() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .running)])
        #expect(watch.newResults(in: [run(1, .failure)]).failed.map(\.id) == [1])
        #expect(watch.newResults(in: [run(1, .failure)]).failed.isEmpty)
    }

    @Test func aRunFirstSeenAlreadyFailedIsAnnounced() {
        // A short run can start and fail between two looks.
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .success)])
        #expect(watch.newResults(in: [run(2, .failure), run(1, .success)]).failed.map(\.id) == [2])
    }

    @Test func aRerunThatFailsAgainIsAnnouncedAgain() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .failure)])
        _ = watch.newResults(in: [run(1, .running)])
        #expect(watch.newResults(in: [run(1, .failure)]).failed.map(\.id) == [1])
    }

    @Test func theFirstRunOfANewWorkflowCounts() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [], repos: ["o/app"])
        #expect(watch.newResults(in: [run(1, .failure)], repos: ["o/app"]).failed.map(\.id) == [1])
    }

    @Test func passingOrCancelledRunsAreNotFailures() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .running), run(2, .running)])
        #expect(watch.newResults(in: [run(1, .success), run(2, .cancelled)]).failed.isEmpty)
    }

    @Test func aRunThatWasRunningAndPassedIsCelebratedOnce() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .running)])
        let results = watch.newResults(in: [run(1, .success)])
        #expect(results.passed.map(\.id) == [1])
        #expect(results.failed.isEmpty)
        #expect(watch.newResults(in: [run(1, .success)]).passed.isEmpty)
    }

    @Test func passesAlreadyThereAtTheFirstLookAreNotCelebrated() {
        var watch = CIRunWatch()
        #expect(watch.newResults(in: [run(1, .success)]).passed.isEmpty)
    }

    @Test func aShortRunThatPassedBetweenTwoLooksIsCelebrated() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .failure)])
        #expect(watch.newResults(in: [run(2, .success), run(1, .failure)]).passed.map(\.id) == [2])
    }

    @Test func aRerunThatPassesIsCelebrated() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .failure)])
        _ = watch.newResults(in: [run(1, .running)])
        #expect(watch.newResults(in: [run(1, .success)]).passed.map(\.id) == [1])
    }

    @Test func cancelledOrSkippedRunsAreNotPasses() {
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .running), run(2, .running)])
        #expect(watch.newResults(in: [run(1, .cancelled), run(2, .neutral)]).passed.isEmpty)
    }

    @Test func aRepositoryFirstSeenLaterIsItsOwnBaseline() {
        // A repository cloned into the Dev folder, or one that couldn't be read at first:
        // its old failures are not news.
        var watch = CIRunWatch()
        _ = watch.newResults(in: [run(1, .success, repo: "app")])
        #expect(watch.newResults(in: [run(1, .success, repo: "app"), run(3, .failure, repo: "site")]).failed.isEmpty)
        _ = watch.newResults(in: [run(4, .running, repo: "site")])
        #expect(watch.newResults(in: [run(4, .failure, repo: "site")]).failed.map(\.id) == [4])
    }
}

struct CIActivityTests {
    @Test func oneFailureNamesTheRepository() {
        #expect(CIActivity.failed([run(1, .failure, repo: "site")]) == .ciFailed(repo: "site", count: 1))
    }

    @Test func severalFailuresAreCounted() {
        let failed = [run(1, .failure, repo: "site", at: 5), run(2, .failure, repo: "api", at: 9)]
        #expect(CIActivity.failed(failed) == .ciFailed(repo: "api", count: 2))
        #expect(CIActivity.failed([]) == nil)
    }

    @Test func onePassNamesTheRepositoryAndSeveralAreCounted() {
        #expect(CIActivity.passed([run(1, .success, repo: "site")]) == .ciPassed(repo: "site", count: 1))
        let passed = [run(1, .success, repo: "site", at: 5), run(2, .success, repo: "api", at: 9)]
        #expect(CIActivity.passed(passed) == .ciPassed(repo: "api", count: 2))
        #expect(CIActivity.passed([]) == nil)
    }

    @Test func aPassIsQuieterThanAFailure() {
        let passed = LiveActivity.ciPassed(repo: "site", count: 1)
        #expect(!passed.isWide)
        #expect(LiveActivity.ciFailed(repo: "site", count: 1).priority < passed.priority)
        #expect(passed.priority < LiveActivity.batteryAlert(.macFull).priority)
        #expect(CIActivity.passSeconds == 4)
    }

    @Test func theFaceCelebratesAPass() {
        #expect(FaceMood.resolve(isOpen: false, activity: .ciPassed(repo: "a", count: 1), idleSeconds: 0) == .celebrating)
        #expect(FaceMood.resolve(isOpen: true, activity: .ciPassed(repo: "a", count: 1), idleSeconds: 0) == .celebrating)
    }

    @Test func runningCountForTheClosedNotch() {
        #expect(CIActivity.running([run(1, .running), run(2, .running), run(3, .success)]) == .ciRunning(count: 2))
        #expect(CIActivity.running([run(3, .success)]) == nil)
    }

    @Test func aFailureIsLoudARunningBuildIsQuiet() {
        let failed = LiveActivity.ciFailed(repo: "site", count: 1)
        let running = LiveActivity.ciRunning(count: 1)
        #expect(failed.isWide)
        #expect(!running.isWide)
        #expect(LiveActivity.timerAlert(.focusEnded).priority < failed.priority)
        #expect(failed.priority < LiveActivity.batteryAlert(.macFull).priority)
        #expect(LiveActivity.download(name: "a", bytes: 1).priority < running.priority)
        #expect(running.priority < LiveActivity.nowPlaying(isPlaying: true).priority)
        #expect(CIActivity.failureSeconds == 6)
    }

    @Test func theFaceIsUpsetWhenABuildFails() {
        #expect(FaceMood.resolve(isOpen: false, activity: .ciFailed(repo: "a", count: 1), idleSeconds: 0) == .upset)
        #expect(FaceMood.resolve(isOpen: true, activity: .ciFailed(repo: "a", count: 1), idleSeconds: 0) == .upset)
        #expect(FaceMood.resolve(isOpen: false, activity: .ciRunning(count: 1), idleSeconds: 0) == .neutral)
    }

    @Test func anUpsetFaceShakesItsHead() {
        #expect(EyeLoop(mood: .upset) == .shake)
        #expect(EyeLoop.shake.swing == EyeSwing(from: EyePose(dy: 0, degrees: -4, dx: -2), to: EyePose(dy: 0, degrees: 4, dx: 2)))
        #expect(EyeLoop.shake.duration == 0.09)
        #expect(EyeLoop.shake.frameRate == 60)
    }
}

struct CIRerunTests {
    @Test func rerunsOnlyTheFailedJobs() {
        let command = GhCommand.rerun(run(123, .failure), executable: "/opt/homebrew/bin/gh")
        #expect(command.arguments == ["run", "rerun", "123", "--failed", "-R", "o/app"])
        #expect(environmentValue("GH_PROMPT_DISABLED", in: command) == "1")
    }

    @Test func onlyFailedOrCancelledRunsCanBeRerun() {
        #expect(run(1, .failure).canRerun)
        #expect(run(1, .cancelled).canRerun)
        #expect(!run(1, .success).canRerun)
        #expect(!run(1, .running).canRerun)
        #expect(!run(1, .neutral).canRerun)
    }
}

struct EyePoseSidewaysTests {
    @Test func dxMovesTheFaceSidewaysEitherWayUp() {
        let size = CGSize(width: 40, height: 18)
        let origin = CGPoint(x: 10, y: 5)
        for yAxisPointsDown in [false, true] {
            let moved = origin.applying(EyePose(dy: 0, degrees: 0, dx: 2).transform(in: size, yAxisPointsDown: yAxisPointsDown))
            #expect(moved == CGPoint(x: 12, y: 5))
        }
    }
}
