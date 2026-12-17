import Testing
@testable import NotchIslandKit

private func node(
    _ number: Int, repo: String = "o/app", title: String = "t", draft: Bool = false, updated: String = "2026-12-16T07:00:00Z",
    review: String = "null", checks: String = "null", url: String? = nil
) -> String {
    let link = url ?? "https://github.com/\(repo)/pull/\(number)"
    let rollup = checks == "null" ? "null" : "{\"state\":\"\(checks)\"}"
    let decision = review == "null" ? "null" : "\"\(review)\""
    return """
    {"number":\(number),"title":"\(title)","url":"\(link)","isDraft":\(draft),"updatedAt":"\(updated)",\
    "repository":{"nameWithOwner":"\(repo)"},"reviewDecision":\(decision),\
    "commits":{"nodes":[{"commit":{"statusCheckRollup":\(rollup)}}]}}
    """
}

private func response(mine: [String], review: [String]) -> String {
    "{\"data\":{\"mine\":{\"nodes\":[\(mine.joined(separator: ","))]},\"review\":{\"nodes\":[\(review.joined(separator: ","))]}}}"
}

private func pr(_ number: Int, role: PullRequest.Role = .reviewRequested, repo: String = "o/app", updated: Double = 0) -> PullRequest {
    PullRequest(
        url: url("https://github.com/\(repo)/pull/\(number)"), slug: repo, number: number, title: "t", isDraft: false,
        updatedAt: unixDate(updated), checks: .none, review: .none, role: role)
}

struct GhPullRequestParserTests {
    @Test func readsEveryField() throws {
        let json = response(mine: [node(7, repo: "o/site", title: "Add the hero", draft: true, review: "CHANGES_REQUESTED", checks: "FAILURE")], review: [])
        let list = try #require(GhPullRequestParser.parse(json))
        let first = try #require(list.first)
        #expect(first.number == 7)
        #expect(first.slug == "o/site")
        #expect(first.repo == "site")
        #expect(first.title == "Add the hero")
        #expect(first.isDraft)
        #expect(first.review == .changesRequested)
        #expect(first.checks == .failing)
        #expect(first.role == .mine)
        #expect(first.url.absoluteString == "https://github.com/o/site/pull/7")
        #expect(first.updatedAt == unixDate(1_797_404_400))
    }

    @Test func mapsChecksAndReviews() throws {
        let json = response(mine: [
            node(1, review: "APPROVED", checks: "SUCCESS"),
            node(2, review: "REVIEW_REQUIRED", checks: "PENDING"),
            node(3, checks: "EXPECTED"),
            node(4, checks: "ERROR"),
            node(5),
        ], review: [])
        let byNumber = Dictionary(uniqueKeysWithValues: try #require(GhPullRequestParser.parse(json)).map { ($0.number, $0) })
        #expect(byNumber[1]?.checks == .passing)
        #expect(byNumber[1]?.review == .approved)
        #expect(byNumber[2]?.checks == .pending)
        #expect(byNumber[2]?.review == .waiting)
        #expect(byNumber[3]?.checks == .pending)
        #expect(byNumber[4]?.checks == .failing)
        #expect(byNumber[5]?.checks == PullRequest.Checks.none)
        #expect(byNumber[5]?.review == PullRequest.Review.none)
    }

    @Test func reviewRequestsComeFirstThenNewestFirst() throws {
        let json = response(
            mine: [node(1, updated: "2026-12-16T09:00:00Z"), node(2, updated: "2026-12-16T10:00:00Z")],
            review: [node(3, repo: "o/api", updated: "2026-12-16T08:00:00Z")]
        )
        let list = try #require(GhPullRequestParser.parse(json))
        #expect(list.map(\.number) == [3, 2, 1])
        #expect(list.map(\.role) == [.reviewRequested, .mine, .mine])
    }

    @Test func onlyGitHubLinksAreKept() throws {
        let json = response(mine: [
            node(1, url: "https://evil.example/o/app/pull/1"),
            node(2, url: "http://github.com/o/app/pull/2"),
            node(3),
        ], review: [])
        #expect(try #require(GhPullRequestParser.parse(json)).map(\.number) == [3])
    }

    @Test func emptyAndUnexpectedOutput() {
        #expect(GhPullRequestParser.parse(response(mine: [], review: [])) == [])
        #expect(GhPullRequestParser.parse("not json") == nil)
        #expect(GhPullRequestParser.parse("{\"errors\":[{\"message\":\"Bad credentials\"}]}") == nil)
    }

    @Test func searchResultsThatAreNotPullRequestsAreSkipped() throws {
        let json = response(mine: ["{}", node(4)], review: [])
        #expect(try #require(GhPullRequestParser.parse(json)).map(\.number) == [4])
    }

    @Test func asksGitHubWithoutPrompting() {
        let command = GhCommand.pullRequests(executable: "/opt/homebrew/bin/gh")
        #expect(command.executable == "/opt/homebrew/bin/gh")
        #expect(Array(command.arguments.prefix(3)) == ["api", "graphql", "-f"])
        #expect(command.arguments.last?.hasPrefix("query=") == true)
        #expect(command.arguments.last?.contains("review-requested:@me") == true)
        #expect(command.arguments.last?.contains("author:@me") == true)
        #expect(environmentValue("GH_PROMPT_DISABLED", in: command) == "1")
    }
}

struct PRReviewWatchTests {
    @Test func requestsAlreadyThereAtTheFirstLookAreNotAnnounced() {
        var watch = PRReviewWatch()
        #expect(watch.newRequests(in: [pr(1)]).isEmpty)
    }

    @Test func aNewRequestIsAnnouncedOnce() {
        var watch = PRReviewWatch()
        _ = watch.newRequests(in: [pr(1)])
        #expect(watch.newRequests(in: [pr(1), pr(2)]).map(\.number) == [2])
        #expect(watch.newRequests(in: [pr(1), pr(2)]).isEmpty)
    }

    @Test func yourOwnPullRequestsAreNotRequests() {
        var watch = PRReviewWatch()
        _ = watch.newRequests(in: [])
        #expect(watch.newRequests(in: [pr(5, role: .mine)]).isEmpty)
    }

    @Test func aRequestMadeAgainIsAnnouncedAgain() {
        var watch = PRReviewWatch()
        _ = watch.newRequests(in: [pr(1)])
        _ = watch.newRequests(in: [])
        #expect(watch.newRequests(in: [pr(1)]).map(\.number) == [1])
    }
}

struct PRActivityTests {
    @Test func oneRequestNamesTheRepositoryAndSeveralAreCounted() {
        #expect(PRActivity.reviewRequested([pr(1, repo: "o/site")]) == .reviewRequested(repo: "site", count: 1))
        let two = [pr(1, repo: "o/site", updated: 5), pr(2, repo: "o/api", updated: 9)]
        #expect(PRActivity.reviewRequested(two) == .reviewRequested(repo: "api", count: 2))
        #expect(PRActivity.reviewRequested([]) == nil)
    }

    @Test func aReviewRequestIsLoudButBelowAFailedBuild() {
        let request = LiveActivity.reviewRequested(repo: "site", count: 1)
        #expect(request.isWide)
        #expect(LiveActivity.ciFailed(repo: "a", count: 1).priority < request.priority)
        #expect(request.priority < LiveActivity.ciPassed(repo: "a", count: 1).priority)
        #expect(PRActivity.seconds == 6)
    }

    @Test func theFaceLooksUpAtAReviewRequest() {
        #expect(FaceMood.resolve(isOpen: false, activity: .reviewRequested(repo: "a", count: 1), idleSeconds: 0) == .alert)
    }
}
