import SwiftUI

/// The picture a wing shows in place of its symbol, if any.
enum ActivityArtwork {
    static func image(for activity: LiveActivity, nowPlaying: NSImage?, sent: NSImage?) -> NSImage? {
        switch activity {
        case .nowPlaying: return nowPlaying
        case .shared: return sent
        default: return nil
        }
    }
}

/// Left and right wing content for a live activity.
struct ActivityWings: View {
    let activity: LiveActivity
    /// Changes with every copy or screenshot, so each one animates.
    let captureID: Int?
    let notchWidth: CGFloat
    let wingWidth: CGFloat
    /// Cover art for Now Playing, or the sent file for AirDrop (see `ActivityArtwork`).
    var artwork: NSImage?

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

    private func thumbnail(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: 20, height: 20)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    private static func captureSymbol(_ kind: CaptureKind) -> String {
        switch kind {
        case .screenshot: return "camera.viewfinder"
        case .image: return "photo"
        case .text: return "doc.on.doc"
        case .plainText: return "textformat"
        }
    }

    private static func captureMessage(_ kind: CaptureKind) -> String {
        switch kind {
        case .screenshot: return "Saved"
        case .image, .text: return "Copied"
        case .plainText(let notice): return notice.message
        }
    }

    @ViewBuilder private var leading: some View {
        switch activity {
        case .capture(let kind):
            Image(systemName: Self.captureSymbol(kind))
                .foregroundStyle(kind.tint)
                .modifier(PopIn())
                .id(captureID)
        case .timerAlert(let transition):
            Image(systemName: transition == .focusEnded ? "cup.and.saucer.fill" : "brain.head.profile")
                .foregroundStyle(transition == .focusEnded ? .green : .red)
                .symbolEffect(.bounce, value: activity)
        case .missed:
            Image(systemName: "tray.full.fill")
                .symbolEffect(.bounce, value: activity)
                .accessibilityLabel("While you focused")
        case .ciFailed:
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(.red)
                .symbolEffect(.bounce, value: activity)
        case .reviewRequested:
            Image(systemName: "text.bubble.fill")
                .foregroundStyle(.orange)
                .symbolEffect(.bounce, value: activity)
        case .ciPassed:
            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: activity)
        case .agentsWaiting:
            Image(systemName: AgentsWaiting.symbol)
                .foregroundStyle(.yellow)
                .symbolEffect(.bounce, value: activity)
        case .agentsDone:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: activity)
        case .commandDone:
            Image(systemName: "terminal.fill")
                .foregroundStyle(.cyan)
                .symbolEffect(.bounce, value: activity)
        case .ciRunning:
            CIRunningIcon()
        case .nowPlaying:
            if let artwork {
                thumbnail(artwork)
            } else {
                Image(systemName: "music.note").foregroundStyle(.pink)
            }
        case .downloaded:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: activity)
        case .shared:
            if let artwork {
                thumbnail(artwork)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "paperplane.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.white, .cyan)
                            .offset(x: 4, y: 4)
                    }
                    .transition(.scale.combined(with: .opacity))
            } else {
                Image(systemName: "paperplane.fill")
                    .foregroundStyle(.cyan)
                    .symbolEffect(.bounce, value: activity)
            }
        case .batteryAlert(let alert):
            switch alert {
            case .macFull:
                Image(systemName: "battery.100percent.bolt").foregroundStyle(.green)
            case .macLow:
                Image(systemName: "battery.25percent").foregroundStyle(.red)
                    .symbolEffect(.pulse)
            case .deviceLow:
                Image(systemName: "headphones").foregroundStyle(.orange)
                    .symbolEffect(.pulse)
            }
        case .busyApp(let alert):
            if let bundle = alert.app.bundle {
                thumbnail(NSWorkspace.shared.icon(forFile: bundle))
            } else {
                Image(systemName: "flame.fill").foregroundStyle(.orange)
            }
        case .update:
            Image(systemName: "sparkles")
                .foregroundStyle(.mint)
                .symbolEffect(.bounce, value: activity)
        case .microphone(let notice):
            Image(systemName: "mic.slash.fill")
                .foregroundStyle(notice == .muted ? .red : .orange)
                .symbolEffect(.bounce, value: activity)
        case .inUse(let device):
            Image(systemName: device == .camera ? "video.fill" : "mic.fill")
                .foregroundStyle(device == .camera ? .green : .orange)
        case .power(let charging, _):
            Image(systemName: charging ? "bolt.fill" : "powerplug")
                .foregroundStyle(charging ? .green : .white.opacity(0.7))
        case .meeting:
            Image(systemName: "calendar").foregroundStyle(.orange)
        case .pomodoro(let isFocus, _, let paused):
            if paused {
                Image(systemName: "pause.circle.fill").foregroundStyle(.yellow)
            } else {
                Image(systemName: isFocus ? "brain.head.profile" : "cup.and.saucer.fill")
                    .foregroundStyle(isFocus ? .red : .green)
            }
        case .download:
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity {
        case .capture(let kind):
            Text(Self.captureMessage(kind)).foregroundStyle(kind.tint)
        case .timerAlert(let transition):
            Text(transition.message)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(transition == .focusEnded ? .green : .red)
                .lineLimit(1)
                .fixedSize()
        case .missed(let news):
            MissedCounts(news: news)
        case .ciFailed(let repo, let count):
            Text(count > 1 ? "\(count) failed" : repo)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.red)
                .truncationMode(.tail)
        case .reviewRequested(let repo, let count):
            Text(count > 1 ? "\(count) reviews" : repo)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.orange)
                .truncationMode(.tail)
        case .ciPassed(let repo, let count):
            Text(count > 1 ? "\(count) passed" : repo)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.green)
                .truncationMode(.tail)
        case .agentsWaiting(let count):
            Text(count > 1 ? "\(count) need you" : "Needs you")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.yellow)
                .fixedSize()
        case .agentsDone(let count):
            Text(count > 1 ? "\(count) done" : "Done")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.green)
        case .commandDone(let program, let duration, let count):
            Group {
                if count > 1 {
                    Text("\(count) done")
                } else {
                    HStack(spacing: 0) {
                        Text(verbatim: program).truncationMode(.tail)
                        // A long name gives way to the time.
                        Text(verbatim: " · " + WingFormat.duration(duration)).monospacedDigit().fixedSize()
                    }
                }
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.cyan)
            .padding(.trailing, 6)
        case .ciRunning(let count, let minutesLeft):
            CIRunningLabel(count: count, minutesLeft: minutesLeft)
        case .nowPlaying(let isPlaying):
            EqualizerBars(isPlaying: isPlaying)
        case .downloaded:
            Text("Done")
        case .shared:
            Text("Sent")
        case .batteryAlert(let alert):
            switch alert {
            case .macFull: Text("Full")
            case .macLow(let percent), .deviceLow(_, let percent): Text(verbatim: String(percent) + "%").monospacedDigit()
            }
        case .busyApp(let alert):
            VStack(spacing: 0) {
                Text(verbatim: alert.app.name).font(.system(size: 9, weight: .semibold))
                Text(verbatim: "\(alert.percent)% CPU").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange).monospacedDigit()
            }
            .truncationMode(.tail)
            .padding(.trailing, 6)
        case .update(let version):
            Text("Update " + version)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.mint)
                .lineLimit(1)
                .fixedSize()
        case .microphone(let notice):
            Text(notice == .muted ? "Mic off" : "Can't mute")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(notice == .muted ? .red : .orange)
                .fixedSize()
        case .inUse(let device):
            Text(device == .camera ? "Camera on" : "Mic on")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(device == .camera ? .green : .orange)
                .lineLimit(1)
                .fixedSize()
        case .power(_, let percent):
            Text("\(percent)%").monospacedDigit()
        case .meeting(_, let startsIn):
            Text(WingFormat.startsIn(startsIn)).monospacedDigit()
        case .pomodoro(_, let remaining, let paused):
            Text(WingFormat.clock(remaining))
                .monospacedDigit()
                .opacity(paused ? 0.6 : 1)
        case .download(_, let bytes, let fraction):
            Text(WingFormat.download(bytes: bytes, fraction: fraction))
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
        }
    }
}

/// "✕2 ✓3 ●1": what failed, finished and else came in during a focus phase.
private struct MissedCounts: View {
    let news: MissedNews

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                count(news.failed, symbol: "xmark", tint: .red)
                count(news.done, symbol: "checkmark", tint: .green)
                count(news.other, symbol: "bell.fill", tint: .orange)
            }
            // Several large numbers don't fit side by side.
            Text("\(news.total) new")
        }
        .font(.system(size: 10, weight: .semibold))
        .padding(.trailing, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(news.spoken)
    }

    @ViewBuilder private func count(_ value: Int, symbol: String, tint: Color) -> some View {
        if value > 0 {
            HStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 8, weight: .heavy))
                Text(verbatim: String(value)).monospacedDigit()
            }
            .fixedSize()
            .foregroundStyle(tint)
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

    /// How long something took: "2:10", or "2h 5m" from an hour on.
    static func duration(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds)
        return whole < 3600 ? clock(TimeInterval(whole)) : TerminalJob.age(whole)
    }

    /// "5m", or "now" once it has started.
    static func startsIn(_ seconds: TimeInterval) -> String {
        seconds <= 30 ? "now" : "\(Int((seconds / 60).rounded(.up)))m"
    }
}

/// Four bars that bounce while music plays.
struct EqualizerBars: View {
    let isPlaying: Bool

    var body: some View {
        EqualizerLayers(isPlaying: isPlaying)
            .frame(width: EqualizerMotion.width, height: 14)
            .accessibilityElement()
            .accessibilityLabel(isPlaying ? "Music playing" : "Music paused")
    }
}
