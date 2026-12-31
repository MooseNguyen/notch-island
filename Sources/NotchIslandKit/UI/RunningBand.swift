import SwiftUI

/// What goes on in the background, in the eye band beside the face: Claude sessions on the left
/// (working, then waiting for the user), running CI builds on the right, each as its icon and how
/// many, then a check mark with how many finished since the notch was last opened. Only this
/// small view watches the sessions, so a change doesn't re-evaluate the whole closed notch.
struct RunningBand: View {
    let builds: Int
    let finished: FinishedWork
    let agents: AgentService

    var body: some View {
        HStack(spacing: 6) {
            if agents.runningCount > 0 {
                RunningCount(count: agents.runningCount, tint: .orange) { AgentsRunningIcon() }
                    .transition(.opacity)
            }
            if agents.waitingCount > 0 {
                RunningCount(count: agents.waitingCount, tint: .yellow) { AgentsWaiting.Icon() }
                    .transition(.opacity)
            }
            if Self.showsDone(finished.sessions.count, running: agents.runningCount, waiting: agents.waitingCount) {
                // Beside other sessions their icon already says whose check mark this is.
                FinishedCount(count: finished.sessions.count, showsStar: agents.runningCount + agents.waitingCount == 0)
                    .accessibilityLabel("Claude sessions done: \(finished.sessions.count)")
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            if !finished.builds.isEmpty {
                FinishedCount(count: finished.builds.count)
                    .accessibilityLabel("CI builds passed: \(finished.builds.count)")
                    .transition(.opacity)
            }
            if builds > 0 {
                RunningCount(count: builds, tint: .yellow) { CIRunningIcon() }
                    .transition(.opacity)
            }
        }
        // Clear of the notch's rounded bottom corners.
        .padding(.horizontal, 14)
    }

    /// Only two marks fit between the notch's edge and the face, and done matters least.
    static func showsDone(_ done: Int, running: Int, waiting: Int) -> Bool {
        done > 0 && (running == 0 || waiting == 0)
    }
}

private struct RunningCount<Icon: View>: View {
    let count: Int
    let tint: Color
    @ViewBuilder let icon: Icon

    var body: some View {
        HStack(spacing: 3) {
            icon
            Text(verbatim: String(count))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .rollingNumber(Double(count))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Stays still, so it costs nothing however long it waits.
private struct FinishedCount: View {
    let count: Int
    var showsStar = false

    var body: some View {
        HStack(spacing: 2) {
            if showsStar {
                Image(systemName: AgentsRunningIcon.symbol).font(.system(size: 9, weight: .bold))
            }
            Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy))
                .modifier(PopIn())
            Text(verbatim: String(count))
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
                .rollingNumber(Double(count))
        }
        .foregroundStyle(.green)
        .accessibilityElement(children: .ignore)
    }
}

/// How a Claude session that waits for the user looks everywhere in the app.
enum AgentsWaiting {
    static let symbol = "exclamationmark.bubble.fill"

    /// Stays still, so it costs nothing however long the session waits.
    struct Icon: View {
        var body: some View {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.yellow)
                .accessibilityLabel("Claude needs you")
        }
    }
}

/// A small star turning slowly while Claude works; still when Reduce Motion is on.
struct AgentsRunningIcon: View {
    static let symbol = "asterisk"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SpinningSymbol(symbol: .agents, isSpinning: !reduceMotion)
            .frame(width: 16, height: 16)
            .accessibilityElement()
            .accessibilityLabel("Claude is working")
    }
}
