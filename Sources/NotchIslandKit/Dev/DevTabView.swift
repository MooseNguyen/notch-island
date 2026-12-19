import SwiftUI

/// Left: the repositories and the commands running in terminals, or CI runs and pull requests.
/// Right: listening ports and Docker containers.
struct DevTabView: View {
    @ObservedObject var service: DevService
    let ci: CIService
    @State private var section = Section.terminals
    @State private var showsAppPorts = false
    @Environment(\.react) private var react

    private enum Section: CaseIterable {
        case terminals, ci

        var title: String {
            switch self {
            case .terminals: return "Terminals"
            case .ci: return "CI & PRs"
            }
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                SegmentedPills(options: Section.allCases, selection: $section, title: \.title)
                switch section {
                case .terminals:
                    Card { repos }
                        .frame(height: repoCardHeight)
                    terminals
                case .ci:
                    Card { CIRunsCard(service: ci) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Divider().overlay(Color.white.opacity(0.15))
            machine
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear { service.setVisible(true) }
        .onDisappear { service.setVisible(false) }
        .onChange(of: service.stopFailed) { old, new in if new.count > old.count { react(.failed) } }
        .onChange(of: service.pullFailed) { old, new in if new.count > old.count { react(.failed) } }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.secondaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
            .padding(.vertical, 2)
    }

    private func rowBackground() -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardFill)
    }

    // MARK: Terminals

    /// Tall enough for three and a half repositories, the half hinting at more below.
    private var repoCardHeight: CGFloat {
        let rows = min(max(CGFloat(service.repos.count), 1.5), 3.5)
        return 42 + rows * 36
    }

    @ViewBuilder private var terminals: some View {
        if let jobs = service.jobs {
            if jobs.isEmpty {
                EmptyTabMessage(symbol: "terminal", text: "No terminals running.\nCommands running in iTerm, Terminal, VS Code or Cursor show up here.")
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(jobs) { job in jobRow(job) }
                    }
                }
                .scrollIndicators(.never)
            }
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func jobRow(_ job: TerminalJob) -> some View {
        let place = [job.folder.map(abbreviated), job.host?.name].compactMap { $0 }.joined(separator: " · ")
        return Button {
            service.showTerminal(of: job)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: job.title)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(verbatim: place)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 6)
                Text(verbatim: job.ageLabel)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(rowBackground())
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(job.host == nil)
        .help(job.host.map { "Show " + $0.name } ?? "")
        .accessibilityLabel("\(job.title), \(place), running for \(job.ageLabel)")
    }

    // MARK: Ports and containers

    private var machine: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ports
                containers
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
    }

    @ViewBuilder private var ports: some View {
        let appPorts = service.ports.filter(\.isFromApp)
        let devPorts = service.ports.filter { !$0.isFromApp }
        sectionTitle("DEV SERVERS")
        if devPorts.isEmpty { note("No dev servers listening.") }
        ForEach(devPorts) { port in portRow(port) }
        if !appPorts.isEmpty {
            Button {
                showsAppPorts.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showsAppPorts ? "chevron.down" : "chevron.right").font(.system(size: 8, weight: .bold))
                    Text(verbatim: String(appPorts.count) + (appPorts.count == 1 ? " port" : " ports") + " of macOS and apps")
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(height: 18)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsAppPorts ? "Shown" : "Hidden")
            if showsAppPorts {
                ForEach(appPorts) { port in portRow(port) }
            }
        }
    }

    @ViewBuilder private var containers: some View {
        sectionTitle("CONTAINERS").padding(.top, 6)
        switch service.containers {
        case .loading: ProgressView().controlSize(.small)
        case .notInstalled: note("Docker isn't installed.")
        case .unavailable: note("Docker isn't running.")
        case .list(let list) where list.isEmpty: note("No containers running.")
        case .list(let list): ForEach(list) { container in containerRow(container) }
        }
    }

    private func containerRow(_ container: DockerContainer) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "shippingbox.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(tint(container.health))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: container.name)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                Text(verbatim: container.image)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(verbatim: container.status)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(container.health == .unhealthy ? .red : Theme.secondaryText)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(rowBackground())
        .help(container.image)
        .accessibilityElement(children: .combine)
    }

    private func tint(_ health: DockerContainer.Health) -> Color {
        switch health {
        case .healthy: return .green
        case .running: return Color(red: 0.35, green: 0.75, blue: 1.0)
        case .starting, .paused: return .yellow
        case .unhealthy: return .red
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
                    Image(systemName: "globe")
                        .font(.system(size: 12))
                        .foregroundStyle(port.isFromApp ? Theme.secondaryText : .green)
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
        .frame(height: 20)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(rowBackground())
    }

    private func stopButton(_ port: ListeningPort) -> some View {
        let armed = service.isArmed(port)
        return Button {
            service.tapStop(port)
            if armed { react(.removed) }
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
                CommitLine(commit: repo.lastCommit)
            }
            Spacer(minLength: 6)
            if service.pullFailed.contains(repo.url) {
                let diverged = repo.status?.hasDiverged == true
                Text(diverged ? "Diverged" : "Pull failed")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
                    .help(diverged
                        ? "Both sides have new commits. Merge or rebase in the terminal."
                        : "Nothing was merged. Run git pull in the terminal to see why.")
            }
            if service.pulling.contains(repo.url) {
                ProgressView().controlSize(.small)
            } else {
                IconButton(symbol: "arrow.down.circle", label: "Pull \(repo.name)") { service.pull(repo) }
                    // Nothing to pull from; a failed status may still work.
                    .disabled(repo.status?.hasUpstream == false)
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
                .foregroundStyle(status.branchState.tint)
                .lineLimit(1)
                .help(branchHelp(status))
                .accessibilityLabel((status.branch ?? "detached") + ", " + branchHelp(status))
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

    /// Says in words what the colour means.
    private func branchHelp(_ status: RepoStatus) -> String {
        switch status.branchState {
        case .conflicted: return "Files in conflict: \(status.conflictedFiles)"
        case .behind: return "Commits to pull: \(status.behind)"
        case .upToDate: return "Nothing to pull"
        }
    }
}

private extension RepoStatus.BranchState {
    var tint: Color {
        switch self {
        case .conflicted: return .red
        case .behind: return .yellow
        case .upToDate: return .green
        }
    }
}

/// "Fix the login page · 4 days ago", kept current once a minute like `RelativeTime`.
struct CommitLine: View {
    let commit: LastCommit?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            Text(text)
                .font(.system(size: 10))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
        }
    }

    private var text: String {
        guard let commit else { return "No commits yet" }
        let when = commit.date.formatted(.relative(presentation: .named))
        return "\(commit.subject) · \(when)"
    }
}
