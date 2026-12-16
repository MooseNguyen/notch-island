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
        HStack(spacing: 6) {
            openButton(run)
            if service.rerunFailed.contains(run.id) {
                Text("Couldn't re-run")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
                    .fixedSize()
            } else if service.rerunning.contains(run.id) {
                ProgressView().controlSize(.mini)
            } else if run.canRerun {
                rerunButton(run)
            }
        }
    }

    private func rerunButton(_ run: CIRun) -> some View {
        let armed = service.isArmed(run)
        return Button {
            service.tapRerun(run)
        } label: {
            Group {
                if armed {
                    Text("Re-run?").font(.system(size: 10, weight: .bold))
                } else {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold))
                }
            }
            .foregroundStyle(armed ? Color.white : Theme.accent)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(Capsule().fill(armed ? Theme.accent : Theme.controlFill))
        }
        .buttonStyle(.plain)
        .help(armed ? "Click again to re-run the failed jobs" : "Re-run the failed jobs")
        .accessibilityLabel(armed ? "Confirm re-running \(run.repo) \(run.workflow)" : "Re-run the failed jobs of \(run.repo) \(run.workflow)")
    }

    private func openButton(_ run: CIRun) -> some View {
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
                        RelativeTime(date: run.createdAt)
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

/// "2 minutes ago", kept current once a minute without redrawing the rest of the card.
private struct RelativeTime: View {
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            Text(date.formatted(.relative(presentation: .named)))
                .font(.system(size: 10))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
        }
    }
}

struct StateIcon: View {
    let state: CIRunState

    var body: some View {
        switch state {
        case .running:
            ProgressView().controlSize(.mini)
        case .success:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failure:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .cancelled, .neutral:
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
        case .cancelled: return "cancelled"
        case .neutral: return "skipped"
        }
    }
}
