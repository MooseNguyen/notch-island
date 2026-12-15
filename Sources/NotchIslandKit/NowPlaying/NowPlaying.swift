import Foundation

enum MusicPlayer: String, CaseIterable {
    case spotify, music

    var bundleID: String {
        switch self {
        case .spotify: return "com.spotify.client"
        case .music: return "com.apple.Music"
        }
    }

    var displayName: String {
        switch self {
        case .spotify: return "Spotify"
        case .music: return "Music"
        }
    }

    /// Posted by the player on every track or play/pause change; reading it needs no permission.
    var notificationName: Notification.Name {
        switch self {
        case .spotify: return Notification.Name("com.spotify.client.PlaybackStateChanged")
        case .music: return Notification.Name("com.apple.Music.playerInfo")
        }
    }
}

struct NowPlayingTrack: Equatable {
    let player: MusicPlayer
    let title: String
    let artist: String?
    let album: String?
    var isPlaying: Bool

    /// Changes when the song changes, not when it pauses.
    var artworkKey: String { player.rawValue + "|" + title + "|" + (artist ?? "") }
}

enum NowPlayingParser {
    /// nil when the player stopped or sent no track name.
    static func track(userInfo: [AnyHashable: Any], player: MusicPlayer) -> NowPlayingTrack? {
        let state = userInfo["Player State"] as? String
        guard state != "Stopped", let title = clean(userInfo["Name"] as? String) else { return nil }
        return NowPlayingTrack(
            player: player,
            title: title,
            artist: clean(userInfo["Artist"] as? String),
            album: clean(userInfo["Album"] as? String),
            isPlaying: state == "Playing"
        )
    }

    /// Trimmed text, or nil when empty.
    static func clean(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}

/// Which player's track to show when both Spotify and Music are open.
struct NowPlayingState {
    private(set) var track: NowPlayingTrack?

    /// A playing track always takes over; a paused one only updates its own player's track
    /// (or fills an empty card); a stop clears only the player that is shown.
    mutating func receive(_ incoming: NowPlayingTrack?, from player: MusicPlayer) {
        if let incoming {
            if incoming.isPlaying || track == nil || track?.player == player { track = incoming }
        } else if track?.player == player {
            track = nil
        }
    }
}

enum SpotifyArtwork {
    static let maxBytes = 2_000_000

    /// Cover art is fetched only from Spotify's image CDN, over https, without credentials.
    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              let host = url.host?.lowercased() else { return false }
        return host == "scdn.co" || host.hasSuffix(".scdn.co")
    }
}

enum AutomationProblem: Equatable {
    /// The user said no in System Settings → Privacy & Security → Automation.
    case denied
    case notRunning
    case failed

    init(errorCode: Int) {
        switch errorCode {
        case -1743: self = .denied
        case -600: self = .notRunning
        default: self = .failed
        }
    }
}
