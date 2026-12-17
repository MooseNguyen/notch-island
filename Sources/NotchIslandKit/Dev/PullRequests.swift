import Foundation

/// An open pull request you wrote, or one waiting for your review.
struct PullRequest: Identifiable, Equatable {
    enum Role: Equatable { case reviewRequested, mine }
    enum Checks: Equatable { case passing, failing, pending, none }
    enum Review: Equatable { case approved, changesRequested, waiting, none }

    let url: URL
    /// `owner/name`.
    let slug: String
    let number: Int
    let title: String
    let isDraft: Bool
    let updatedAt: Date
    let checks: Checks
    let review: Review
    let role: Role

    var id: URL { url }
    var repo: String { slug.split(separator: "/").last.map(String.init) ?? slug }
}

/// Both lists in one GitHub call. The text is fixed: nothing from outside goes into it.
enum PullRequestQuery {
    static let text = """
    query { \
    mine: search(query: "is:pr is:open author:@me archived:false", type: ISSUE, first: 20) { nodes { ...pr } } \
    review: search(query: "is:pr is:open review-requested:@me archived:false", type: ISSUE, first: 20) { nodes { ...pr } } \
    } \
    fragment pr on PullRequest { number title url isDraft updatedAt repository { nameWithOwner } reviewDecision \
    commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } }
    """
}

/// Reads the `gh api graphql` answer to `PullRequestQuery`.
enum GhPullRequestParser {
    private struct Response: Decodable {
        let data: Lists
    }

    private struct Lists: Decodable {
        let mine: Search
        let review: Search
    }

    private struct Search: Decodable {
        let nodes: [Node]
    }

    /// Every field is optional: a search result that is not a pull request comes back empty.
    private struct Node: Decodable {
        let number: Int?
        let title: String?
        let url: String?
        let isDraft: Bool?
        let updatedAt: String?
        let repository: Repository?
        let reviewDecision: String?
        let commits: Commits?
    }

    private struct Repository: Decodable { let nameWithOwner: String }
    private struct Commits: Decodable { let nodes: [CommitNode] }
    private struct CommitNode: Decodable { let commit: Commit }
    private struct Commit: Decodable { let statusCheckRollup: Rollup? }
    private struct Rollup: Decodable { let state: String }

    /// Review requests first, then your own; each newest first. nil when the output is not
    /// the expected JSON (GitHub's errors included). Links that do not point to
    /// https://github.com are dropped, since a click opens them.
    static func parse(_ json: String) -> [PullRequest]? {
        guard let response = try? JSONDecoder().decode(Response.self, from: Data(json.utf8)) else { return nil }
        let dates = ISO8601DateFormatter()
        func read(_ nodes: [Node], role: PullRequest.Role) -> [PullRequest] {
            nodes.compactMap { node in
                guard let number = node.number, let title = node.title, let slug = node.repository?.nameWithOwner,
                      let link = node.url.flatMap(URL.init(string:)), link.scheme == "https", link.host == "github.com",
                      let updatedAt = node.updatedAt.flatMap(dates.date(from:)) else { return nil }
                return PullRequest(
                    url: link, slug: slug, number: number, title: title, isDraft: node.isDraft ?? false,
                    updatedAt: updatedAt,
                    checks: checks(node.commits?.nodes.last?.commit.statusCheckRollup?.state),
                    review: review(node.reviewDecision),
                    role: role
                )
            }
            .sorted { $0.updatedAt > $1.updatedAt }
        }
        let requests = read(response.data.review.nodes, role: .reviewRequested)
        let mine = read(response.data.mine.nodes, role: .mine).filter { own in !requests.contains { $0.url == own.url } }
        return requests + mine
    }

    private static func checks(_ state: String?) -> PullRequest.Checks {
        switch state {
        case "SUCCESS": return .passing
        case "FAILURE", "ERROR": return .failing
        case "PENDING", "EXPECTED": return .pending
        default: return .none
        }
    }

    private static func review(_ decision: String?) -> PullRequest.Review {
        switch decision {
        case "APPROVED": return .approved
        case "CHANGES_REQUESTED": return .changesRequested
        case "REVIEW_REQUIRED": return .waiting
        default: return .none
        }
    }
}

/// Finds review requests that arrived since the last look; nothing is new at the first one.
struct PRReviewWatch {
    private var known: Set<URL>?

    mutating func newRequests(in pullRequests: [PullRequest]) -> [PullRequest] {
        let requests = pullRequests.filter { $0.role == .reviewRequested }
        defer { known = Set(requests.map(\.url)) }
        guard let known else { return [] }
        return requests.filter { !known.contains($0.url) }
    }
}

/// What the closed notch shows when someone asks for your review.
enum PRActivity {
    static let seconds: TimeInterval = 6

    static func reviewRequested(_ requests: [PullRequest]) -> LiveActivity? {
        guard let newest = requests.max(by: { $0.updatedAt < $1.updatedAt }) else { return nil }
        return .reviewRequested(repo: newest.repo, count: requests.count)
    }
}

/// What the PRs list shows.
enum PRPhase: Equatable {
    case loading
    /// The last call failed and nothing was read before.
    case unavailable
    case list([PullRequest])
}
