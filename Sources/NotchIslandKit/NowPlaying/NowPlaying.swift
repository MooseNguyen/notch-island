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

/// MediaRemote command IDs (MRCommand).
enum MediaCommand: Int, CaseIterable {
    case play = 0
    case pause = 1
    case togglePlayPause = 2
    case stop = 3
    case nextTrack = 4
    case previousTrack = 5
    case seek = 24
}

struct NowPlayingTrack: Equatable {
    /// The app playing: Spotify, Music, a browser for YouTube…
    let appBundleID: String
    let title: String
    let artist: String?
    let album: String?
    var isPlaying: Bool
    var duration: TimeInterval?
    /// Playback position at `elapsedAt`.
    var elapsed: TimeInterval?
    var elapsedAt: Date?
    /// What the player accepts; nil when unknown (then every button is offered).
    var supportedCommands: Set<MediaCommand>?

    init(appBundleID: String, title: String, artist: String?, album: String?, isPlaying: Bool) {
        self.appBundleID = appBundleID
        self.title = title
        self.artist = artist
        self.album = album
        self.isPlaying = isPlaying
    }

    init(player: MusicPlayer, title: String, artist: String?, album: String?, isPlaying: Bool) {
        self.init(appBundleID: player.bundleID, title: title, artist: artist, album: album, isPlaying: isPlaying)
    }

    /// Spotify or Music, which the Apple Events fallback can drive.
    var player: MusicPlayer? { MusicPlayer.allCases.first { $0.bundleID == appBundleID } }

    /// Changes when the song changes, not when it pauses.
    var artworkKey: String { appBundleID + "|" + title + "|" + (artist ?? "") }

    func supports(_ command: MediaCommand) -> Bool {
        supportedCommands?.contains(command) ?? true
    }

    /// Where playback is now: it moves on from `elapsed` only while playing.
    func position(at now: Date) -> TimeInterval? {
        guard let elapsed else { return nil }
        var position = elapsed
        if isPlaying, let elapsedAt { position += max(0, now.timeIntervalSince(elapsedAt)) }
        if let duration, duration > 0 { position = min(position, duration) }
        return position
    }
}

enum PlaybackTime {
    /// "1:05", "1:02:05", or "--:--" when unknown.
    static func label(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "--:--" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        let paddedSeconds = secs < 10 ? "0" + String(secs) : String(secs)
        if hours > 0 {
            let paddedMinutes = minutes < 10 ? "0" + String(minutes) : String(minutes)
            return String(hours) + ":" + paddedMinutes + ":" + paddedSeconds
        }
        return String(minutes) + ":" + paddedSeconds
    }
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
/// One line from the adapter's `stream` output.
enum MediaRemoteUpdate: Equatable {
    case track(NowPlayingTrack, artwork: Data?)
    /// Nothing is playing anywhere.
    case nothing
}

enum MediaRemoteParser {
    private static let timestampFormat: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// nil for lines that aren't now-playing data.
    static func update(line: Data) -> MediaRemoteUpdate? {
        guard let root = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              root["type"] as? String == "data",
              let payload = root["payload"] as? [String: Any] else { return nil }
        guard let title = NowPlayingParser.clean(payload["title"] as? String) else { return .nothing }
        // Web players report a helper process (WebKit, Chrome Helper); show the browser.
        let app = NowPlayingParser.clean(payload["parentApplicationBundleIdentifier"] as? String)
            ?? NowPlayingParser.clean(payload["bundleIdentifier"] as? String)
            ?? ""
        var track = NowPlayingTrack(
            appBundleID: app,
            title: title,
            artist: NowPlayingParser.clean(payload["artist"] as? String),
            album: NowPlayingParser.clean(payload["album"] as? String),
            isPlaying: payload["playing"] as? Bool ?? false
        )
        track.duration = (payload["duration"] as? NSNumber)?.doubleValue
        track.elapsed = (payload["elapsedTime"] as? NSNumber)?.doubleValue
        track.elapsedAt = (payload["timestamp"] as? String).flatMap(date(from:))
        if let commands = payload["supportedCommands"] as? [[String: Any]] {
            track.supportedCommands = Set(commands.compactMap { command in
                guard command["enabled"] as? Bool ?? true, let id = command["id"] as? Int else { return nil }
                return MediaCommand(rawValue: id)
            })
        }
        let artwork = (payload["artworkData"] as? String).flatMap { Data(base64Encoded: $0) }
        return .track(track, artwork: artwork)
    }

    private static func date(from text: String) -> Date? {
        if let date = timestampFormat.date(from: text) { return date }
        return ISO8601DateFormatter().date(from: text)
    }
}

/// Decides what an update means for the cover on screen, so the same picture is decoded once.
/// The adapter sends it again with every play, pause and seek.
struct CoverFilter {
    enum Change: Equatable {
        case keep, clear
        case show(Data)
    }

    private var key: String?
    private var data: Data?

    /// - Parameter key: the song (`NowPlayingTrack.artworkKey`).
    mutating func receive(key: String, data: Data?) -> Change {
        let isNewSong = key != self.key
        self.key = key
        guard let data else {
            // Covers can arrive after their song, and updates may leave them out.
            guard isNewSong else { return .keep }
            self.data = nil
            return .clear
        }
        guard data != self.data else { return .keep }
        self.data = data
        return .show(data)
    }

    mutating func reset() {
        self = CoverFilter()
    }
}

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
