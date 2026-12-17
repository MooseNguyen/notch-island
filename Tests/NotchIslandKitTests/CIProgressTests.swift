import Testing
@testable import NotchIslandKit

private func run(
    _ id: Int, _ state: CIRunState, workflow: String = "CI", repo: String = "app",
    started: Double? = nil, updated: Double? = nil
) -> CIRun {
    CIRun(id: id, repo: repo, slug: "o/" + repo, workflow: workflow, branch: "main", title: "t", state: state,
          createdAt: unixDate(started ?? 0), url: githubURL(id),
          startedAt: started.map(unixDate), updatedAt: updated.map(unixDate))
}

struct CIRunTimesTests {
    @Test func readsWhenARunStartedAndLastChanged() throws {
        let json = """
        [{"conclusion":"success","createdAt":"2026-12-16T07:10:00Z","databaseId":2,"displayTitle":"x","headBranch":"main","startedAt":"2026-12-16T07:10:39Z","status":"completed","updatedAt":"2026-12-16T07:14:09Z","url":"https://github.com/o/r/actions/runs/2","workflowName":"CI"}]
        """
        let parsed = try #require(GhRunParser.parse(json, repo: GitHubRepo(owner: "o", name: "r")))
        let done = try #require(parsed.first)
        #expect(done.startedAt == unixDate(1_797_405_039))
        #expect(done.duration == 210)
    }

    @Test func onlyAFinishedRunHasADuration() {
        #expect(run(1, .running, started: 100, updated: 160).duration == nil)
        #expect(run(2, .success, started: 100).duration == nil)
        #expect(run(3, .success, started: 100, updated: 90).duration == nil)
    }

    @Test func theRunListAsksForTheTimes() {
        #expect(GhCommand.fields.contains("startedAt"))
        #expect(GhCommand.fields.contains("updatedAt"))
    }
}

struct CIEstimateTests {
    @Test func expectsAsLongAsTheLastPassOfTheSameWorkflow() {
        let building = run(5, .running, started: 1_000)
        let runs = [
            building,
            run(4, .success, started: 600, updated: 810),
            run(3, .success, started: 300, updated: 400),
            run(2, .success, workflow: "Release", started: 200, updated: 700),
            run(6, .failure, started: 900, updated: 905),
        ]
        #expect(CIEstimate.expected(for: building, among: runs) == 210)
    }

    @Test func failuresAndOtherRepositoriesSetNoExpectation() {
        let building = run(5, .running, started: 1_000)
        #expect(CIEstimate.expected(for: building, among: [building, run(4, .failure, started: 600, updated: 810)]) == nil)
        #expect(CIEstimate.expected(for: building, among: [building, run(4, .success, repo: "site", started: 600, updated: 810)]) == nil)
    }
}

struct CIProgressTests {
    @Test func countsFromTheStartTowardsTheExpectation() {
        let progress = CIProgress(run: run(5, .running, started: 1_000), expected: 210, now: unixDate(1_130))
        #expect(progress.elapsed == 130)
        #expect(progress.remaining == 80)
        #expect(progress.fraction == 130.0 / 210.0)
    }

    @Test func theBarStopsShortWhenABuildRunsLong() {
        let progress = CIProgress(run: run(5, .running, started: 1_000), expected: 210, now: unixDate(1_400))
        #expect(progress.fraction == 0.95)
        #expect(progress.remaining == 0)
    }

    @Test func withoutAnExpectationOnlyTheElapsedTimeIsKnown() {
        let progress = CIProgress(run: run(5, .running, started: 1_000), expected: nil, now: unixDate(1_030))
        #expect(progress.elapsed == 30)
        #expect(progress.fraction == nil)
        #expect(progress.remaining == nil)
    }

    @Test func aClockWithMinutesAndSeconds() {
        #expect(CIProgress.clock(5) == "0:05")
        #expect(CIProgress.clock(130) == "2:10")
        #expect(CIProgress.clock(3_725) == "1:02:05")
        #expect(CIProgress.clock(-3) == "0:00")
    }
}

struct CIRunningActivityTests {
    let passed = run(4, .success, started: 600, updated: 810)

    @Test func oneBuildShowsTheMinutesLeft() {
        let building = run(5, .running, started: 1_000)
        #expect(CIActivity.running([building, passed], now: unixDate(1_130)) == .ciRunning(count: 1, minutesLeft: 2))
        #expect(CIActivity.running([building, passed], now: unixDate(1_200)) == .ciRunning(count: 1, minutesLeft: 1))
    }

    @Test func aBuildPastItsExpectationOrWithoutOneShowsTheCount() {
        let building = run(5, .running, started: 1_000)
        #expect(CIActivity.running([building, passed], now: unixDate(1_300)) == .ciRunning(count: 1))
        #expect(CIActivity.running([building], now: unixDate(1_100)) == .ciRunning(count: 1))
    }

    @Test func severalBuildsShowTheCount() {
        let runs = [run(5, .running, started: 1_000), run(6, .running, started: 1_050), passed]
        #expect(CIActivity.running(runs, now: unixDate(1_100)) == .ciRunning(count: 2))
    }
}
