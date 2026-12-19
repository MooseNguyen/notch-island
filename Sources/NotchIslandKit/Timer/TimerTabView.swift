import SwiftUI

struct TimerTabView: View {
    @ObservedObject var service: PomodoroService
    @Environment(\.react) private var react
    /// The mode Start begins while idle.
    @State private var startMode: Pomodoro.Phase = .focus

    private var shownMode: Binding<Pomodoro.Phase> {
        Binding(
            get: { service.state.phase == .idle ? startMode : service.state.phase },
            set: { startMode = $0 }
        )
    }

    private var tint: Color {
        switch service.state.phase {
        case .idle: return .white.opacity(0.35)
        case .focus: return .orange
        case .rest: return .green
        }
    }

    private var display: TimeInterval {
        guard service.state.phase == .idle else { return service.remaining }
        let minutes = startMode == .rest ? service.state.breakMinutes : service.state.focusMinutes
        return TimeInterval(minutes * 60)
    }

    var body: some View {
        HStack(spacing: 28) {
            ZStack {
                ProgressRing(progress: service.progress, tint: tint)
                VStack(spacing: 0) {
                    Text(WingFormat.clock(display))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                    Text(shownMode.wrappedValue == .rest ? "Break" : "Focus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .frame(width: 112, height: 112)
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 10) {
                SegmentedPills(options: [Pomodoro.Phase.focus, .rest], selection: shownMode) { $0 == .focus ? "Focus" : "Break" }
                    .disabled(service.state.phase != .idle)

                HStack(spacing: 10) {
                    if service.state.phase == .idle {
                        PillButton(title: "Start", symbol: "play.fill", tint: Theme.action) {
                            startMode == .rest ? service.startBreak() : service.start()
                            react(.timerStarted)
                        }
                    } else {
                        if service.state.isPaused {
                            PillButton(title: "Resume", symbol: "play.fill", tint: Theme.action) {
                                service.resume()
                                react(.timerStarted)
                            }
                        } else {
                            PillButton(title: "Pause", symbol: "pause.fill", tint: Theme.action, action: service.pause)
                        }
                        CircleButton(symbol: "stop.fill", label: "Stop timer", action: service.stop)
                    }
                    CircleButton(symbol: "arrow.counterclockwise", label: "Reset timer and sessions", action: service.reset)
                    CircleButton(symbol: "forward.end.fill", label: service.state.phase == .rest ? "End break" : "Skip to break", action: service.skip)
                        .disabled(service.state.phase == .idle)
                }

                HStack(spacing: 6) {
                    let filled = Pomodoro.filledDots(completed: service.state.completedFocusSessions)
                    ForEach(0..<Pomodoro.sessionsPerCycle, id: \.self) { index in
                        Circle()
                            .fill(index < filled ? Color.orange : Color.white.opacity(0.25))
                            .frame(width: 8, height: 8)
                    }
                    Text(sessionsText)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.leading, 4)
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            FocusWeekCard(service: service)
        }
        .padding(.leading, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sessionsText: String {
        let count = service.state.completedFocusSessions
        return count == 1 ? "1 session completed" : "\(count) sessions completed"
    }
}
