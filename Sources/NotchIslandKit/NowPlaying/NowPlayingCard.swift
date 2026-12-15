import SwiftUI

/// The Island's Now Playing card: cover, song, controls, and the output device as a menu
/// (it replaces the old Output card).
struct NowPlayingCard: View {
    @ObservedObject var nowPlaying: NowPlayingService
    @ObservedObject var audio: AudioOutputService

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                if let track = nowPlaying.track {
                    songRow(track)
                    if nowPlaying.deniedPlayer == track.player {
                        Button("Allow control in Settings…", action: nowPlaying.openAutomationSettings)
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.orange)
                    } else {
                        controls(track)
                    }
                } else {
                    CardTitle(text: "Now Playing", symbol: "music.note")
                    Text("Play something in Spotify or Music")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                outputMenu
            }
        }
        .onAppear { nowPlaying.setVisible(true) }
        .onDisappear { nowPlaying.setVisible(false) }
    }

    private func songRow(_ track: NowPlayingTrack) -> some View {
        HStack(spacing: 8) {
            Group {
                if let artwork = nowPlaying.artwork {
                    Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.white.opacity(0.08))
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
                Text(track.artist ?? track.player.displayName)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func controls(_ track: NowPlayingTrack) -> some View {
        HStack(spacing: 18) {
            IconButton(symbol: "backward.fill", label: "Previous track", size: 13, action: nowPlaying.previous)
            IconButton(symbol: track.isPlaying ? "pause.fill" : "play.fill", label: track.isPlaying ? "Pause" : "Play", size: 16, action: nowPlaying.playPause)
            IconButton(symbol: "forward.fill", label: "Next track", size: 13, action: nowPlaying.next)
        }
        .frame(maxWidth: .infinity)
    }

    private var outputMenu: some View {
        let current = audio.devices.first { $0.id == audio.currentID }
        return Menu {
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
