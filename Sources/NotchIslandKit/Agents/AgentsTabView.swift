import SwiftUI

/// Claude Code sessions open now, and the Claude app's recent chats.
struct AgentsTabView: View {
    @ObservedObject var service: AgentService

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Card { open }
            Card { recent }
        }
        .onAppear { service.setVisible(true) }
        .onDisappear { service.setVisible(false) }
    }

    private var open: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(text: openTitle, symbol: AgentsRunningIcon.symbol)
            if !service.hasLoaded {
                loading
            } else if service.isUnreadable {
                EmptyTabMessage(symbol: "exclamationmark.triangle", text: "Couldn't read Claude Code's sessions. An update may have changed their format.")
            } else if service.live.isEmpty {
                EmptyTabMessage(symbol: "moon.zzz", text: "No open Claude Code sessions.")
            } else {
                list(service.live, showsState: true)
            }
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 6) {
            CardTitle(text: "Recent chats", symbol: "clock.arrow.circlepath")
            if !service.hasLoaded {
                loading
            } else if service.recent.isEmpty {
                EmptyTabMessage(symbol: "bubble.left.and.bubble.right", text: "No other chats in the Claude app.")
            } else {
                list(service.recent, showsState: false)
            }
        }
    }

    private var openTitle: String {
        let waiting = service.live.filter(\.isWaiting).count
        let running = service.live.filter(\.isRunning).count
        var parts = ["Open sessions"]
        if waiting > 0 { parts.append("\(waiting) waiting") }
        if running > 0 { parts.append("\(running) running") }
        return parts.joined(separator: " · ")
    }

    private var loading: some View {
        ProgressView()
            .controlSize(.small)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func list(_ sessions: [AgentSession], showsState: Bool) -> some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                ForEach(sessions) { session in
                    AgentRow(session: session, showsState: showsState) { service.open(session) }
                }
            }
        }
        .scrollIndicators(.never)
    }
}

private struct AgentRow: View {
    let session: AgentSession
    let showsState: Bool
    let onOpen: () -> Void

    var body: some View {
        if session.link == nil {
            content
                .help("Started in a terminal")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken + ". Started in a terminal")
        } else {
            Button(action: onOpen) { content }
                .buttonStyle(.plain)
                .help("Open in Claude")
                .accessibilityLabel(spoken + ". Opens in Claude")
        }
    }

    private var spoken: String {
        session.title + ", " + session.project + (showsState ? ", " + spokenState : "")
    }

    private var spokenState: String {
        switch session.state {
        case .idle: return "idle"
        case .running: return "running"
        case .waiting: return "needs you"
        }
    }

    private var content: some View {
        HStack(spacing: 8) {
            if showsState {
                Group {
                    switch session.state {
                    case .running:
                        AgentsRunningIcon()
                    case .waiting:
                        AgentsWaiting.Icon()
                    case .idle:
                        Circle()
                            .strokeBorder(Theme.secondaryText, lineWidth: 1.5)
                            .frame(width: 8, height: 8)
                    }
                }
                .frame(width: 16, height: 16)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: session.title)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                Text(verbatim: session.project)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            switch session.state {
            case .running:
                timer(.orange)
            case .waiting:
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Needs you")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.yellow)
                        .fixedSize()
                    timer(.yellow)
                }
            case .idle:
                RelativeTime(date: session.since)
                    .fixedSize()
            }
        }
        .frame(minHeight: 30)
        .contentShape(Rectangle())
    }

    private func timer(_ tint: Color) -> some View {
        Text(session.since, style: .timer)
            .font(.system(size: 10, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(tint)
            .multilineTextAlignment(.trailing)
            .frame(width: 56, alignment: .trailing)
    }
}
