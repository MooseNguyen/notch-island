import SwiftUI

/// GitHub Actions runs in the Dev tab: running runs first, then each repository's latest result.
struct CIRunsCard: View {
    @ObservedObject var service: CIService

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(text: "CI", symbol: "checkmark.seal")
            content
        }
        .onAppear { service.setVisible(true) }
        .onDisappear { service.setVisible(false) }
    }

    @ViewBuilder private var content: some View {
        switch service.phase {
        case .loading:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ghMissing:
            EmptyTabMessage(symbol: "terminal", text: "Install GitHub CLI (gh) to see CI runs.")
        case .noRepos:
            EmptyTabMessage(symbol: "folder", text: "No GitHub repositories in the Dev folder.")
        case .unavailable:
            EmptyTabMessage(symbol: "wifi.exclamationmark", text: "Couldn't load runs. Check the connection or run gh auth login.")
        case .runs(let runs) where runs.isEmpty:
            EmptyTabMessage(symbol: "checkmark.seal", text: "No workflow runs.")
        case .runs(let runs):
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(runs) { run in
                        row(run)
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }

    private func row(_ run: CIRun) -> some View {
        let when = run.createdAt.formatted(.relative(presentation: .named))
        return Button {
            service.open(run)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                StateIcon(state: run.state)
                    .frame(width: 14, height: 14)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(verbatim: run.repo + " · " + run.workflow)
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(when)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Text(verbatim: run.branch)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                            .layoutPriority(1)
                        Text(verbatim: run.title)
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
        .help("Open this run on GitHub")
        .accessibilityLabel("\(run.repo), \(run.workflow), \(run.state.spoken), \(run.branch), \(run.title), \(when). Opens on GitHub")
    }
}

private struct StateIcon: View {
    let state: CIRunState

    var body: some View {
        switch state {
        case .running:
            ProgressView().controlSize(.mini)
        case .success:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failure:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .neutral:
            Image(systemName: "minus.circle.fill").foregroundStyle(Theme.secondaryText)
        }
    }
}

private extension CIRunState {
    var spoken: String {
        switch self {
        case .running: return "running"
        case .success: return "passed"
        case .failure: return "failed"
        case .neutral: return "cancelled or skipped"
        }
    }
}
