import SwiftUI

/// The Island's Now Playing card: cover, song and play/pause/skip, and the output device as
/// a menu. Clicking the song opens the Music tab.
struct NowPlayingCard: View {
    @ObservedObject var nowPlaying: NowPlayingService
    @ObservedObject var audio: AudioOutputService
    let onOpen: () -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                if let track = nowPlaying.track {
                    Button(action: onOpen) {
                        SongSummary(track: track, artwork: nowPlaying.artwork, artworkSize: 40)
                    }
                    .buttonStyle(.plain)
                    .help("Open the Music tab")
                    if let player = track.player, nowPlaying.deniedPlayer == player {
                        AutomationNotice(nowPlaying: nowPlaying)
                    } else {
                        TransportControls(nowPlaying: nowPlaying, track: track, compact: true)
                    }
                } else {
                    CardTitle(text: "Now Playing", symbol: "music.note")
                    Text(nowPlaying.coversAllApps ? "Nothing is playing" : "Play something in Spotify or Music")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                OutputMenu(audio: audio)
            }
        }
        .onAppear { nowPlaying.setVisible(true) }
        .onDisappear { nowPlaying.setVisible(false) }
    }
}

/// Cover, title and artist (or the app's name).
struct SongSummary: View {
    let track: NowPlayingTrack
    let artwork: NSImage?
    let artworkSize: CGFloat
    var titleSize: CGFloat = 12

    var body: some View {
        HStack(spacing: artworkSize > 60 ? 16 : 8) {
            Cover(artwork: artwork, size: artworkSize)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: titleSize, weight: .bold))
                    .lineLimit(artworkSize > 60 ? 2 : 1)
                Text(track.artist ?? NowPlayingService.appName(for: track.appBundleID))
                    .font(.system(size: titleSize - 2))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                if artworkSize > 60, track.artist != nil {
                    Text(NowPlayingService.appName(for: track.appBundleID))
                        .font(.system(size: titleSize - 4, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct Cover: View {
    let artwork: NSImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let artwork {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.08))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Previous, play/pause, next, and (in the Music tab) stop. Buttons the player doesn't
/// accept are dimmed.
struct TransportControls: View {
    @ObservedObject var nowPlaying: NowPlayingService
    let track: NowPlayingTrack
    let compact: Bool
    @Environment(\.react) private var react

    var body: some View {
        HStack(spacing: compact ? 18 : 36) {
            button("backward.fill", "Previous track", .previousTrack, size: compact ? 13 : 22, action: nowPlaying.previous)
            button(track.isPlaying ? "pause.fill" : "play.fill", track.isPlaying ? "Pause" : "Play", .togglePlayPause,
                   size: compact ? 16 : 32, action: nowPlaying.playPause)
            button("forward.fill", "Next track", .nextTrack, size: compact ? 13 : 22, action: nowPlaying.next)
            if !compact {
                button("stop.fill", "Stop", .stop, size: 20, action: nowPlaying.stop)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func button(_ symbol: String, _ label: String, _ command: MediaCommand, size: CGFloat, action: @escaping () -> Void) -> some View {
        let enabled = track.supports(command) || (command == .togglePlayPause && (track.supports(.play) || track.supports(.pause)))
        return IconButton(symbol: symbol, label: label, size: size) {
            action()
            react(.musicControlled)
        }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
    }
}

struct AutomationNotice: View {
    @ObservedObject var nowPlaying: NowPlayingService

    var body: some View {
        Button("Allow control in Settings…", action: nowPlaying.openAutomationSettings)
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.orange)
    }
}

/// The sound output device, as a menu.
struct OutputMenu: View {
    @ObservedObject var audio: AudioOutputService

    var body: some View {
        let current = audio.devices.first { $0.id == audio.currentID }
        Menu {
            ForEach(audio.devices) { device in
                Button {
                    audio.select(device)
                } label: {
                    if device.id == audio.currentID {
                        Label(device.name, systemImage: "checkmark")
                    } else {
                        Text(device.name)
                    }
                }
            }
        } label: {
            Label(current?.name ?? "No output device", systemImage: "hifispeaker.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .disabled(audio.devices.isEmpty)
        .help("Sound output")
    }
}
