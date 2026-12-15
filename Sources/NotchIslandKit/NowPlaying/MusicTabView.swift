import SwiftUI

/// The Music tab: the cover on top, then song and app, a timeline you can drag to seek (when
/// the player allows it), previous / play-pause / next / stop, and the output device.
struct MusicTabView: View {
    @ObservedObject var nowPlaying: NowPlayingService
    let audio: AudioOutputService

    private static let coverSize: CGFloat = 120

    var body: some View {
        Group {
            if let track = nowPlaying.track {
                VStack(spacing: 10) {
                    Cover(artwork: nowPlaying.artwork, size: Self.coverSize)
                    VStack(spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 15, weight: .bold))
                            .lineLimit(1)
                        Text(subtitle(for: track))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                    }
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .combine)
                    Timeline(nowPlaying: nowPlaying, track: track)
                    if let player = track.player, nowPlaying.deniedPlayer == player {
                        AutomationNotice(nowPlaying: nowPlaying)
                    } else {
                        TransportControls(nowPlaying: nowPlaying, track: track, compact: false)
                    }
                    OutputMenu(audio: audio)
                }
                .padding(.horizontal, 24)
            } else {
                EmptyTabMessage(
                    symbol: "music.note",
                    text: nowPlaying.coversAllApps
                        ? "Nothing is playing.\nMusic, Spotify, YouTube and other players show up here."
                        : "Nothing is playing.\nPlay something in Spotify or Music."
                )
            }
        }
        .onAppear { nowPlaying.setVisible(true) }
        .onDisappear { nowPlaying.setVisible(false) }
    }

    /// "Artist · App", or just the app when there is no artist.
    private func subtitle(for track: NowPlayingTrack) -> String {
        let app = NowPlayingService.appName(for: track.appBundleID)
        guard let artist = track.artist else { return app }
        return artist + " · " + app
    }
}

/// Elapsed time, a bar, and the duration. Ticks once a second, only while playing.
private struct Timeline: View {
    @ObservedObject var nowPlaying: NowPlayingService
    let track: NowPlayingTrack
    @State private var dragFraction: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let duration = track.duration ?? 0
            let position = track.position(at: context.date)
            let fraction = dragFraction ?? (duration > 0 ? (position ?? 0) / duration : 0)
            VStack(spacing: 4) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(Color.white).frame(width: max(0, proxy.size.width * fraction))
                    }
                    .frame(height: 5)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(seekGesture(width: proxy.size.width, duration: duration), including: nowPlaying.canSeek ? .all : .none)
                }
                .frame(height: 14)
                HStack {
                    Text(PlaybackTime.label(dragFraction.map { $0 * duration } ?? position))
                    Spacer()
                    Text(PlaybackTime.label(duration > 0 ? duration : nil))
                }
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
            }
        }
        .help(nowPlaying.canSeek ? "Drag to jump" : "This player can't jump from here")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue(PlaybackTime.label(track.position(at: Date())) + " of " + PlaybackTime.label(track.duration))
    }

    private func seekGesture(width: CGFloat, duration: TimeInterval) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in dragFraction = min(1, max(0, value.location.x / max(width, 1))) }
            .onEnded { value in
                let fraction = min(1, max(0, value.location.x / max(width, 1)))
                nowPlaying.seek(to: fraction * duration)
                dragFraction = nil
            }
    }
}
