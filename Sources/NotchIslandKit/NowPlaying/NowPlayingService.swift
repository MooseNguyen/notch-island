import AppKit
import os

/// What is playing, in any app. The main source is `MediaRemoteSource` (every player,
/// covers, position, commands, no permission). If it doesn't work on this macOS, the service
/// falls back to Spotify and Music: track changes from the players' own notifications, and
/// play/pause/skip and covers through Apple Events, which macOS asks about once per player
/// (Automation). Scripts only run against a player that is already open, so a command never
/// launches it, and before the user has said yes they only run on a click or while the
/// Now Playing card or Music tab is showing, never out of the blue.
final class NowPlayingService: ObservableObject {
    @Published private(set) var track: NowPlayingTrack?
    @Published private(set) var artwork: NSImage?
    /// Set when the user has refused Automation for the shown player.
    @Published private(set) var deniedPlayer: MusicPlayer?

    private let activities: LiveActivityCenter
    private var state = NowPlayingState()
    private var observers: [NSObjectProtocol] = []
    /// The song whose cover the Apple Events fallback shows or is fetching.
    private var artworkKey: String?
    /// The same for covers sent by the adapter.
    private var coverFilter = CoverFilter()
    private var viewers = ViewerCount()
    private var mediaRemote: MediaRemoteSource?
    /// NSAppleScript and the permission check block; they run here, one at a time.
    private let queue = DispatchQueue(label: "dev.notchisland.nowplaying")
    private let log = Logger(subsystem: "dev.notchisland.app", category: "nowplaying")

    init(activities: LiveActivityCenter) {
        self.activities = activities
    }

    func start() {
        let center = DistributedNotificationCenter.default()
        observers = MusicPlayer.allCases.map { player in
            center.addObserver(forName: player.notificationName, object: nil, queue: .main) { [weak self] note in
                guard let self, self.mediaRemote == nil else { return }
                let track = note.userInfo.flatMap { NowPlayingParser.track(userInfo: $0, player: player) }
                self.receive(track, from: player, interactive: false)
            }
        }
        mediaRemote = MediaRemoteSource(
            onUpdate: { [weak self] update in self?.receive(update) },
            onUnavailable: { [weak self] in self?.mediaRemoteUnavailable() }
        )
        mediaRemote?.start()
        // The adapter is a child process; don't leave it behind on Quit. (If the app crashes,
        // the adapter dies on its next write to the closed pipe.)
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.mediaRemote?.stop()
        })
    }

    deinit {
        observers.forEach(DistributedNotificationCenter.default().removeObserver)
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// True while every app's playback is available (not only Spotify and Music).
    var coversAllApps: Bool { mediaRemote != nil }

    /// The Now Playing card appeared or went away. While it shows, a player that was already
    /// playing before launch is asked what it plays (this may bring up the Automation prompt).
    func setVisible(_ visible: Bool) {
        guard viewers.set(visible) == .started, mediaRemote == nil else { return }
        if let track {
            if artwork == nil { loadArtwork(for: track, interactive: true) }
        } else {
            MusicPlayer.allCases.filter(Self.isRunning).forEach { query($0, interactive: true) }
        }
    }

    func playPause() { perform(.togglePlayPause, script: "playpause") }
    func next() { perform(.nextTrack, script: "next track") }
    func previous() { perform(.previousTrack, script: "previous track") }

    /// Spotify has no "stop"; there it pauses.
    func stop() {
        perform(.stop, script: track?.player == .music ? "stop" : "pause")
    }

    /// Only with the adapter; Spotify and Music alone can't seek from here.
    func seek(to seconds: TimeInterval) {
        guard let mediaRemote, track?.supports(.seek) == true else { return }
        mediaRemote.seek(to: seconds)
        // Show the new position now; the adapter confirms it a moment later.
        track?.elapsed = seconds
        track?.elapsedAt = Date()
    }

    var canSeek: Bool { mediaRemote != nil && track?.supports(.seek) == true && (track?.duration ?? 0) > 0 }

    private func perform(_ command: MediaCommand, script verb: String) {
        if let mediaRemote {
            mediaRemote.send(command)
        } else {
            self.command(verb)
        }
    }

    func openAutomationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - State

    private func receive(_ update: MediaRemoteUpdate) {
        switch update {
        case .nothing:
            publish(nil)
            clearArtwork()
        case .track(let incoming, let artworkData):
            publish(incoming)
            switch coverFilter.receive(key: incoming.artworkKey, data: artworkData) {
            case .keep: break
            case .clear: artwork = nil
            case .show(let data): artwork = NSImage(data: data)
            }
        }
    }

    private func mediaRemoteUnavailable() {
        mediaRemote = nil
        publish(state.track)
        clearArtwork()
    }

    private func clearArtwork() {
        if artwork != nil { artwork = nil }
        artworkKey = nil
        coverFilter.reset()
    }

    private func publish(_ newTrack: NowPlayingTrack?) {
        if track != newTrack { track = newTrack }
        if let newTrack, newTrack.isPlaying {
            activities.post(.nowPlaying(isPlaying: true))
        } else {
            activities.clear(kindOf: .nowPlaying(isPlaying: true))
        }
    }

    private func receive(_ incoming: NowPlayingTrack?, from player: MusicPlayer, interactive: Bool) {
        state.receive(incoming, from: player)
        publish(state.track)
        guard let track else {
            clearArtwork()
            return
        }
        if track.artworkKey != artworkKey {
            artwork = nil
            artworkKey = track.artworkKey
            loadArtwork(for: track, interactive: interactive || viewers.isActive)
        }
    }

    // MARK: - Apple Events

    private func command(_ verb: String) {
        guard let player = track?.player else { return }
        // Bundle IDs and verbs are constants: no outside text ever reaches the script.
        run("tell application id \"\(player.bundleID)\" to \(verb)", on: player, interactive: true) { _ in }
    }

    private func query(_ player: MusicPlayer, interactive: Bool) {
        let source = """
        tell application id "\(player.bundleID)"
            if player state is stopped then return {}
            set t to current track
            return {name of t, artist of t, album of t, player state is playing}
        end tell
        """
        run(source, on: player, interactive: interactive) { [weak self] result in
            guard let result, result.numberOfItems >= 4,
                  let title = NowPlayingParser.clean(result.atIndex(1)?.stringValue) else { return }
            let track = NowPlayingTrack(
                player: player,
                title: title,
                artist: NowPlayingParser.clean(result.atIndex(2)?.stringValue),
                album: NowPlayingParser.clean(result.atIndex(3)?.stringValue),
                isPlaying: result.atIndex(4)?.booleanValue ?? false
            )
            self?.receive(track, from: player, interactive: interactive)
        }
    }

    private func loadArtwork(for track: NowPlayingTrack, interactive: Bool) {
        let key = track.artworkKey
        guard let player = track.player else { return }
        switch player {
        case .music:
            let source = "tell application id \"\(MusicPlayer.music.bundleID)\" to get raw data of artwork 1 of current track"
            run(source, on: .music, interactive: interactive) { [weak self] result in
                guard let data = result?.data, let image = NSImage(data: data) else { return }
                self?.setArtwork(image, for: key)
            }
        case .spotify:
            let source = "tell application id \"\(MusicPlayer.spotify.bundleID)\" to get artwork url of current track"
            run(source, on: .spotify, interactive: interactive) { [weak self] result in
                guard let text = result?.stringValue, let url = URL(string: text), SpotifyArtwork.isAllowed(url) else { return }
                self?.download(url, for: key)
            }
        }
    }

    private func download(_ url: URL, for key: String) {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 10)
        request.httpShouldHandleCookies = false
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let data, data.count <= SpotifyArtwork.maxBytes,
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let image = NSImage(data: data) else { return }
            DispatchQueue.main.async { self?.setArtwork(image, for: key) }
        }
        .resume()
    }

    private func setArtwork(_ image: NSImage, for key: String) {
        guard key == artworkKey else { return }  // the song changed meanwhile
        artwork = image
    }

    /// Runs `source` against `player` off the main thread and calls back on main with the
    /// result, or nil. Without `interactive` it runs only if Automation is already allowed.
    private func run(_ source: String, on player: MusicPlayer, interactive: Bool, completion: @escaping (NSAppleEventDescriptor?) -> Void) {
        queue.async { [weak self] in
            guard Self.isRunning(player) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let permission = Self.permission(for: player, ask: interactive)
            guard permission == noErr else {
                DispatchQueue.main.async {
                    if permission == OSStatus(errAEEventNotPermitted) { self?.deniedPlayer = player }
                    completion(nil)
                }
                return
            }
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            let problem = (error?[NSAppleScript.errorNumber] as? Int).map(AutomationProblem.init(errorCode:))
            if let problem, problem != .notRunning {
                self?.log.error("Apple Event to \(player.displayName, privacy: .public) failed: \(String(describing: problem), privacy: .public)")
            }
            DispatchQueue.main.async {
                if problem == .denied { self?.deniedPlayer = player }
                if problem == nil, self?.deniedPlayer == player { self?.deniedPlayer = nil }
                completion(problem == nil ? result : nil)
            }
        }
    }

    /// "Microsoft Edge", "Spotify"… for a bundle ID.
    static func appName(for bundleID: String) -> String {
        if let cached = appNames[bundleID] { return cached }
        let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            ?? bundleID
        appNames[bundleID] = name
        return name
    }

    private static var appNames: [String: String] = [:]

    private static func isRunning(_ player: MusicPlayer) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleID).isEmpty
    }

    /// noErr when allowed. With `ask`, macOS shows its prompt the first time.
    private static func permission(for player: MusicPlayer, ask: Bool) -> OSStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: player.bundleID)
        guard let address = target.aeDesc else { return OSStatus(procNotFound) }
        return AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, ask)
    }
}
