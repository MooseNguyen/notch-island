import SwiftUI

/// What goes on in the background, in the eye band beside the face: working Claude sessions on
/// the left, running CI builds on the right, each as its icon and how many, then a check mark with how many finished since the
/// notch was last opened. Only this small
/// view watches the sessions, so a change doesn't re-evaluate the whole closed notch.
struct RunningBand: View {
    let builds: Int
    let finished: FinishedWork
    @ObservedObject var agents: AgentService

    var body: some View {
        HStack(spacing: 6) {
            if agents.runningCount > 0 {
                RunningCount(count: agents.runningCount, tint: .orange) { AgentsRunningIcon() }
                    .transition(.opacity)
            }
            if !finished.sessions.isEmpty {
                // Beside the working ones the star is already there.
                FinishedCount(count: finished.sessions.count, showsStar: agents.runningCount == 0)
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
        }
        .foregroundStyle(.green)
        .accessibilityElement(children: .ignore)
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
