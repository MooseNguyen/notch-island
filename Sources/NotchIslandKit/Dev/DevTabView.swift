import SwiftUI

/// Listening ports, git repositories of the Dev folder and their GitHub Actions runs.
struct DevTabView: View {
    @ObservedObject var service: DevService
    let ci: CIService

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Card { ports }
                .frame(width: 240)
            Card { repos }
            Card { CIRunsCard(service: ci) }
                .frame(width: 300)
        }
        .onAppear { service.setVisible(true) }
        .onDisappear { service.setVisible(false) }
    }

    // MARK: Ports

    private var ports: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(text: "Ports", symbol: "network")
            if service.ports.isEmpty {
                EmptyTabMessage(symbol: "network.slash", text: "No listening ports.")
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(service.ports) { port in
                            portRow(port)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func portRow(_ port: ListeningPort) -> some View {
        let link = "http://localhost\(port.portLabel)"
        let spoken = "Port \(String(port.port)), \(port.command). Opens in the browser"
        return HStack(spacing: 8) {
            Button {
                service.openInBrowser(port)
            } label: {
                HStack(spacing: 8) {
                    Text(port.portLabel)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .frame(width: 64, alignment: .leading)
                    Text(verbatim: port.command)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                    Text(port.pidLabel)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Theme.secondaryText)
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open \(link)")
            .accessibilityLabel(spoken)

            if service.stopFailed.contains(port.id) {
                Text("Couldn't stop")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
            } else if port.isOwn {
                stopButton(port)
            }
        }
        .frame(height: 22)
    }

    private func stopButton(_ port: ListeningPort) -> some View {
        let armed = service.isArmed(port)
        return Button {
            service.tapStop(port)
        } label: {
            Text(armed ? "Stop?" : "Stop")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(armed ? Color.white : Color.red)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Capsule().fill(armed ? Color.red : Theme.controlFill))
        }
        .buttonStyle(.plain)
        .help(armed ? "Click again to stop \(port.command)" : "Stop \(port.command)")
        .accessibilityLabel(armed ? "Confirm stopping \(port.command)" : "Stop \(port.command)")
    }

    // MARK: Repositories

    private var repos: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(text: "Repos · \(foldersTitle)", symbol: "arrow.triangle.branch")
            if !service.folderExists {
                EmptyTabMessage(symbol: "folder.badge.questionmark", text: "Folders not found. Choose others in Settings.")
            } else if service.repos.isEmpty {
                EmptyTabMessage(symbol: "folder", text: "No git repositories in these folders.")
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(service.repos) { repo in
                            repoRow(repo)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func repoRow(_ repo: RepoSnapshot) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(repo.label).font(.system(size: 12, weight: .bold)).lineLimit(1)
                    RepoBadges(repo: repo)
                }
                Text(repo.commitLine)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if service.fetchFailed.contains(repo.url) {
                Text("Fetch failed")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
            }
            if service.fetching.contains(repo.url) {
                ProgressView().controlSize(.small)
            } else {
                IconButton(symbol: "arrow.down.circle", label: "Fetch \(repo.name)") { service.fetch(repo) }
            }
            IconButton(symbol: "terminal", label: "Open \(repo.name) in the terminal") { service.openInTerminal(repo) }
            IconButton(symbol: "folder", label: "Show \(repo.name) in Finder") { service.revealInFinder(repo) }
        }
        .frame(minHeight: 30)
    }


    /// The folder itself when there is one, else how many.
    private var foldersTitle: String {
        let folders = service.folderURLs
        return folders.count == 1 ? abbreviated(folders[0].path) : "\(folders.count) folders"
    }

    private func abbreviated(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}

/// Branch, changed files and ahead/behind, shared by the Dev tab and the Island's Dev card.
struct RepoBadges: View {
    let repo: RepoSnapshot

    var body: some View {
        if let status = repo.status {
            Text(status.branch ?? "detached")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.accent)
                .lineLimit(1)
            if status.changedFiles > 0 {
                Label(String(status.changedFiles), systemImage: "pencil")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.yellow)
                    .help("\(status.changedFiles) changed files")
            }
            if status.hasUpstream {
                Text(verbatim: "↑" + String(status.ahead) + " ↓" + String(status.behind))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(status.ahead + status.behind > 0 ? Color.white : Theme.secondaryText)
                    .help("Not pushed: \(status.ahead), not pulled: \(status.behind)")
            }
        } else {
            Text("status unavailable")
                .font(.system(size: 10))
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

extension RepoSnapshot {
    /// "Fix the login page · 4 days ago".
    var commitLine: String {
        guard let commit = lastCommit else { return "No commits yet" }
        let when = commit.date.formatted(.relative(presentation: .named))
        return "\(commit.subject) · \(when)"
    }
}
