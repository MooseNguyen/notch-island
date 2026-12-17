import Testing
@testable import NotchIslandKit

struct GitHubRemoteTests {
    @Test func readsTheUsualRemoteForms() {
        let expected = GitHubRepo(owner: "MooseNguyen", name: "notch-island")
        #expect(GitHubRemote.parse("git@github.com:MooseNguyen/notch-island.git") == expected)
        #expect(GitHubRemote.parse("https://github.com/MooseNguyen/notch-island.git") == expected)
        #expect(GitHubRemote.parse("https://github.com/MooseNguyen/notch-island") == expected)
        #expect(GitHubRemote.parse("https://github.com/MooseNguyen/notch-island/\n") == expected)
        #expect(GitHubRemote.parse("ssh://git@github.com/MooseNguyen/notch-island.git") == expected)
        #expect(expected.slug == "MooseNguyen/notch-island")
    }

    @Test func keepsDotsAndUnderscoresInNames() {
        #expect(GitHubRemote.parse("git@github.com:my_org/site.io.git") == GitHubRepo(owner: "my_org", name: "site.io"))
    }

    @Test func skipsOtherHostsAndUnsafeNames() {
        #expect(GitHubRemote.parse("git@gitlab.com:me/app.git") == nil)
        #expect(GitHubRemote.parse("https://github.com.evil.dev/me/app") == nil)
        #expect(GitHubRemote.parse("https://github.com/-R/app") == nil)
        #expect(GitHubRemote.parse("https://github.com/me/--json") == nil)
        #expect(GitHubRemote.parse("https://github.com/me/a b") == nil)
        #expect(GitHubRemote.parse("https://github.com/me") == nil)
        #expect(GitHubRemote.parse("https://github.com/me/app/extra") == nil)
        #expect(GitHubRemote.parse("") == nil)
    }
}

struct GhRunParserTests {
    let json = """
    [{"conclusion":"","createdAt":"2026-12-16T07:20:00Z","databaseId":4,"displayTitle":"Add the CI card","headBranch":"main","status":"in_progress","url":"https://github.com/o/r/actions/runs/4","workflowName":"CI"},
     {"conclusion":"","createdAt":"2026-12-16T07:19:00Z","databaseId":3,"displayTitle":"Queued","headBranch":"main","status":"queued","url":"https://github.com/o/r/actions/runs/3","workflowName":"CI"},
     {"conclusion":"success","createdAt":"2026-12-16T07:10:39Z","databaseId":2,"displayTitle":"Keep pinned clips on top","headBranch":"main","status":"completed","url":"https://github.com/o/r/actions/runs/2","workflowName":"CI"},
     {"conclusion":"timed_out","createdAt":"2026-12-16T07:00:00Z","databaseId":1,"displayTitle":"Slow","headBranch":"v1.3.0","status":"completed","url":"https://github.com/o/r/actions/runs/1","workflowName":"Release"}]
    """

    @Test func readsEveryField() throws {
        let runs = try #require(GhRunParser.parse(json, repo: GitHubRepo(owner: "o", name: "r")))
        #expect(runs.count == 4)
        let done = runs[2]
        #expect(done.id == 2)
        #expect(done.repo == "r")
        #expect(done.slug == "o/r")
        #expect(done.workflow == "CI")
        #expect(done.branch == "main")
        #expect(done.title == "Keep pinned clips on top")
        #expect(done.state == .success)
        #expect(done.createdAt == unixDate(1_797_405_039))
        #expect(done.url.absoluteString == "https://github.com/o/r/actions/runs/2")
    }

    @Test func mapsStatusAndConclusionToFourStates() {
        func state(_ status: String, _ conclusion: String) -> CIRunState {
            CIRunState(status: status, conclusion: conclusion)
        }
        #expect(state("in_progress", "") == .running)
        #expect(state("queued", "") == .running)
        #expect(state("waiting", "") == .running)
        #expect(state("pending", "") == .running)
        #expect(state("requested", "") == .running)
        #expect(state("completed", "success") == .success)
        #expect(state("completed", "failure") == .failure)
        #expect(state("completed", "timed_out") == .failure)
        #expect(state("completed", "startup_failure") == .failure)
        #expect(state("completed", "action_required") == .failure)
        #expect(state("completed", "cancelled") == .cancelled)
        #expect(state("completed", "skipped") == .neutral)
        #expect(state("completed", "something_new") == .neutral)
    }

    @Test func invalidJSONIsAFailureNotAnEmptyList() {
        #expect(GhRunParser.parse("gh: not logged in", repo: GitHubRepo(owner: "o", name: "r")) == nil)
        #expect(GhRunParser.parse("[]", repo: GitHubRepo(owner: "o", name: "r")) == [])
    }

    @Test func dropsRunsThatDoNotLinkToGitHub() throws {
        let tampered = """
        [{"conclusion":"success","createdAt":"2026-12-16T07:10:39Z","databaseId":9,"displayTitle":"x","headBranch":"main","status":"completed","url":"https://evil.example/runs/9","workflowName":"CI"},
         {"conclusion":"success","createdAt":"2026-12-16T07:10:39Z","databaseId":8,"displayTitle":"x","headBranch":"main","status":"completed","url":"http://github.com/o/r/actions/runs/8","workflowName":"CI"},
         {"conclusion":"success","createdAt":"not a date","databaseId":7,"displayTitle":"x","headBranch":"main","status":"completed","url":"https://github.com/o/r/actions/runs/7","workflowName":"CI"}]
        """
        #expect(try #require(GhRunParser.parse(tampered, repo: GitHubRepo(owner: "o", name: "r"))).isEmpty)
    }
}

struct CIRunSelectionTests {
    func run(_ id: Int, _ repo: String, _ state: CIRunState, at seconds: Double) -> CIRun {
        CIRun(id: id, repo: repo, slug: "o/" + repo, workflow: "CI", branch: "main", title: "t\(id)", state: state,
              createdAt: unixDate(seconds), url: githubURL(id))
    }

    @Test func runningRunsFirstThenTheNewestFinishedRunOfEachRepo() {
        let visible = CIRunSelection.visible([
            "a": [run(1, "a", .running, at: 100), run(2, "a", .success, at: 90), run(3, "a", .failure, at: 80)],
            "b": [run(4, "b", .running, at: 120), run(5, "b", .running, at: 110), run(6, "b", .failure, at: 95)],
            "c": [run(7, "c", .neutral, at: 50), run(8, "c", .success, at: 40)],
            "d": [],
        ])
        #expect(visible.map(\.id) == [4, 5, 1, 6, 2, 7])
    }

    @Test func nothingToShow() {
        #expect(CIRunSelection.visible([:]).isEmpty)
    }
}

struct GhCommandTests {
    let repo = GitHubRepo(owner: "o", name: "r")

    @Test func listsRunsOfOneRepoWithoutPrompting() {
        let command = GhCommand.runList(repo, executable: "/opt/homebrew/bin/gh")
        #expect(command.executable == "/opt/homebrew/bin/gh")
        #expect(command.arguments == [
            "run", "list", "-R", "o/r", "--limit", "5",
            "--json", "databaseId,status,conclusion,workflowName,headBranch,displayTitle,createdAt,startedAt,updatedAt,url",
        ])
        #expect(environmentValue("GH_PROMPT_DISABLED", in: command) == "1")
        #expect(environmentValue("GH_NO_UPDATE_NOTIFIER", in: command) == "1")
    }

    @Test func findsHomebrewGhBeforeTheIntelPath() {
        #expect(GhCommand.locate { _ in true } == "/opt/homebrew/bin/gh")
        #expect(GhCommand.locate { $0 == "/usr/local/bin/gh" } == "/usr/local/bin/gh")
        #expect(GhCommand.locate { _ in false } == nil)
    }

    @Test func readsTheOriginRemote() {
        let command = GitCommand.originURL(repo: url("file:///Users/me/Dev/app"))
        #expect(command.arguments.suffix(3) == ["config", "--get", "remote.origin.url"])
        #expect(Array(command.arguments.prefix(2)) == ["-c", "core.fsmonitor=false"])
    }
}

struct CIPhaseTests {
    let runs = [CIRun(id: 1, repo: "r", slug: "o/r", workflow: "CI", branch: "main", title: "t", state: .success,
                      createdAt: unixDate(0), url: githubURL(1))]

    @Test func missingGhComesFirst() {
        #expect(CIPhase.resolve(ghFound: false, repoCount: 0, loadedAny: false, runs: []) == .ghMissing)
    }

    @Test func noGitHubRepositories() {
        #expect(CIPhase.resolve(ghFound: true, repoCount: 0, loadedAny: false, runs: []) == .noRepos)
    }

    @Test func everyCallFailedIsUnavailable() {
        #expect(CIPhase.resolve(ghFound: true, repoCount: 2, loadedAny: false, runs: runs) == .unavailable)
    }

    @Test func showsWhatLoaded() {
        #expect(CIPhase.resolve(ghFound: true, repoCount: 2, loadedAny: true, runs: runs) == .runs(runs))
        #expect(CIPhase.resolve(ghFound: true, repoCount: 2, loadedAny: true, runs: []) == .runs([]))
    }
}
