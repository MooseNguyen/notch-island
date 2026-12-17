import SwiftUI

/// Open pull requests in the CI card: review requests first, then your own.
struct PullRequestList: View {
    @ObservedObject var service: CIService

    var body: some View {
        if service.phase == .ghMissing {
            EmptyTabMessage(symbol: "terminal", text: "Install GitHub CLI (gh) to see pull requests.")
        } else {
            switch service.prPhase {
            case .loading:
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .unavailable:
                EmptyTabMessage(symbol: "wifi.exclamationmark", text: "Couldn't load pull requests. Check the connection or run gh auth login.")
            case .list(let pullRequests) where pullRequests.isEmpty:
                EmptyTabMessage(symbol: "arrow.triangle.pull", text: "No open pull requests.")
            case .list(let pullRequests):
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(pullRequests) { row($0) }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func row(_ pullRequest: PullRequest) -> some View {
        Button {
            service.open(pullRequest)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                ChecksIcon(checks: pullRequest.checks)
                    .frame(width: 14, height: 14)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(verbatim: pullRequest.repo + " #" + String(pullRequest.number))
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        RelativeTime(date: pullRequest.updatedAt)
                    }
                    HStack(spacing: 4) {
                        ForEach(Self.tags(pullRequest), id: \.text) { tag in
                            Text(tag.text)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(tag.color)
                                .fixedSize()
                        }
                        Text(verbatim: pullRequest.title)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(minHeight: 30)
        .help("Open this pull request on GitHub")
        .accessibilityLabel(Self.spoken(pullRequest))
    }

    private struct Tag {
        let text: String
        let color: Color
    }

    private static func tags(_ pullRequest: PullRequest) -> [Tag] {
        var tags: [Tag] = []
        if pullRequest.role == .reviewRequested { tags.append(Tag(text: "Review", color: .orange)) }
        if pullRequest.isDraft { tags.append(Tag(text: "Draft", color: Theme.secondaryText)) }
        switch pullRequest.review {
        case .approved: tags.append(Tag(text: "Approved", color: .green))
        case .changesRequested: tags.append(Tag(text: "Changes", color: .red))
        case .waiting, .none: break
        }
        return tags
    }

    private static func spoken(_ pullRequest: PullRequest) -> String {
        let parts = [
            pullRequest.repo + " pull request " + String(pullRequest.number),
            pullRequest.title,
            pullRequest.role == .reviewRequested ? "waiting for your review" : nil,
            pullRequest.isDraft ? "draft" : nil,
            pullRequest.review == .approved ? "approved" : pullRequest.review == .changesRequested ? "changes requested" : nil,
            pullRequest.checks.spoken,
        ]
        return parts.compactMap { $0 }.joined(separator: ", ") + ". Opens on GitHub"
    }
}

private struct ChecksIcon: View {
    let checks: PullRequest.Checks

    var body: some View {
        switch checks {
        case .passing:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failing:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .pending:
            Image(systemName: "clock.fill").foregroundStyle(.yellow)
        case .none:
            Image(systemName: "arrow.triangle.pull").foregroundStyle(Theme.secondaryText)
        }
    }
}

private extension PullRequest.Checks {
    var spoken: String? {
        switch self {
        case .passing: return "checks passed"
        case .failing: return "checks failed"
        case .pending: return "checks running"
        case .none: return nil
        }
    }
}
