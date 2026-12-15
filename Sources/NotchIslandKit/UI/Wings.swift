import SwiftUI

/// Left and right wing content for a live activity.
struct ActivityWings: View {
    let activity: LiveActivity
    let notchWidth: CGFloat
    let wingWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            leading
                .frame(width: wingWidth)
            Color.clear.frame(width: notchWidth)
            trailing
                .frame(width: wingWidth)
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var leading: some View {
        switch activity {
        case .capture(let kind):
            Image(systemName: kind == .screenshot ? "camera.viewfinder" : kind == .image ? "photo" : "doc.on.doc")
                .foregroundStyle(.cyan)
                .symbolEffect(.bounce, value: activity)
        case .timerAlert(let transition):
            Image(systemName: transition == .focusEnded ? "cup.and.saucer.fill" : "brain.head.profile")
                .foregroundStyle(transition == .focusEnded ? .green : .red)
                .symbolEffect(.bounce, value: activity)
        case .power(let charging, _):
            Image(systemName: charging ? "bolt.fill" : "powerplug")
                .foregroundStyle(charging ? .green : .white.opacity(0.7))
        case .meeting:
            Image(systemName: "calendar").foregroundStyle(.orange)
        case .pomodoro(let isFocus, _):
            Image(systemName: isFocus ? "brain.head.profile" : "cup.and.saucer.fill")
                .foregroundStyle(isFocus ? .red : .green)
        case .download:
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity {
        case .capture(let kind):
            Text(kind == .screenshot ? "Saved" : "Copied").foregroundStyle(.cyan)
        case .timerAlert(let transition):
            Text(transition.message)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(transition == .focusEnded ? .green : .red)
                .lineLimit(1)
                .fixedSize()
        case .power(_, let percent):
            Text("\(percent)%").monospacedDigit()
        case .meeting(_, let startsIn):
            Text(WingFormat.startsIn(startsIn)).monospacedDigit()
        case .pomodoro(_, let remaining):
            Text(WingFormat.clock(remaining)).monospacedDigit()
        case .download(_, let bytes, let fraction):
            Text(WingFormat.download(bytes: bytes, fraction: fraction))
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
        }
    }
}

enum WingFormat {
    /// "42%" when the total is known, else the size so far ("5 MB").
    static func download(bytes: Int64, fraction: Double?) -> String {
        if let fraction { return "\(Int(fraction * 100))%" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// "12:05" for minutes and seconds.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// "5m", or "now" once it has started.
    static func startsIn(_ seconds: TimeInterval) -> String {
        seconds <= 30 ? "now" : "\(Int((seconds / 60).rounded(.up)))m"
    }
}
