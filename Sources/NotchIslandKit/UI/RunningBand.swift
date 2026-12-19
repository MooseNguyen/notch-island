import SwiftUI

/// What goes on in the background, in the eye band beside the face: working Claude sessions on
/// the left, running CI builds on the right, each as its icon and how many. Only this small
/// view watches the sessions, so a change doesn't re-evaluate the whole closed notch.
struct RunningBand: View {
    let builds: Int
    @ObservedObject var agents: AgentService

    var body: some View {
        HStack(spacing: 0) {
            if agents.runningCount > 0 {
                RunningCount(count: agents.runningCount, tint: .orange) { AgentsRunningIcon() }
                    .transition(.opacity)
            }
            Spacer()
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
