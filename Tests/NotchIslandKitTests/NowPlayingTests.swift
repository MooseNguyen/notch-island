import Testing
@testable import NotchIslandKit

struct NowPlayingParserTests {
    @Test func spotifyNotification() {
        let info: [AnyHashable: Any] = ["Name": "Song", "Artist": "Band", "Album": "LP", "Player State": "Playing", "Track ID": "spotify:track:1"]
        #expect(NowPlayingParser.track(userInfo: info, player: .spotify)
            == NowPlayingTrack(player: .spotify, title: "Song", artist: "Band", album: "LP", isPlaying: true))
    }

    @Test func musicNotificationPaused() {
        let info: [AnyHashable: Any] = ["Name": "Tune", "Artist": "Singer", "Player State": "Paused"]
        #expect(NowPlayingParser.track(userInfo: info, player: .music)
            == NowPlayingTrack(player: .music, title: "Tune", artist: "Singer", album: nil, isPlaying: false))
    }

    @Test func stoppedOrNamelessMeansNothing() {
        #expect(NowPlayingParser.track(userInfo: ["Name": "Song", "Player State": "Stopped"], player: .spotify) == nil)
        #expect(NowPlayingParser.track(userInfo: ["Player State": "Playing"], player: .spotify) == nil)
        #expect(NowPlayingParser.track(userInfo: ["Name": "  ", "Player State": "Playing"], player: .music) == nil)
    }
}

struct NowPlayingStateTests {
    let spotifySong = NowPlayingTrack(player: .spotify, title: "A", artist: "X", album: nil, isPlaying: true)
    let musicSong = NowPlayingTrack(player: .music, title: "B", artist: "Y", album: nil, isPlaying: true)

    @Test func latestPlayingPlayerWins() {
        var state = NowPlayingState()
        state.receive(spotifySong, from: .spotify)
        state.receive(musicSong, from: .music)
        #expect(state.track == musicSong)
    }

    @Test func anotherPlayerPausingDoesNotHideTheCurrentOne() {
        var state = NowPlayingState()
        state.receive(spotifySong, from: .spotify)
        var paused = musicSong
        paused.isPlaying = false
        state.receive(paused, from: .music)
        #expect(state.track == spotifySong)
    }

    @Test func theCurrentPlayerStoppingClearsIt() {
        var state = NowPlayingState()
        state.receive(spotifySong, from: .spotify)
        state.receive(nil, from: .spotify)
        #expect(state.track == nil)
    }

    @Test func pausingKeepsTheTrackForTheCard() {
        var state = NowPlayingState()
        state.receive(spotifySong, from: .spotify)
        var paused = spotifySong
        paused.isPlaying = false
        state.receive(paused, from: .spotify)
        #expect(state.track == paused)
    }
}

struct NowPlayingSafetyTests {
    @Test func artworkOnlyFromSpotifysImageServerOverHTTPS() {
        #expect(SpotifyArtwork.isAllowed(url("https://i.scdn.co/image/ab67616d0000b273")))
        #expect(SpotifyArtwork.isAllowed(url("https://mosaic.scdn.co/640/abc")))
        #expect(!SpotifyArtwork.isAllowed(url("http://i.scdn.co/image/1")))
        #expect(!SpotifyArtwork.isAllowed(url("https://evil.example/i.scdn.co")))
        #expect(!SpotifyArtwork.isAllowed(url("https://scdn.co.evil.example/image")))
        #expect(!SpotifyArtwork.isAllowed(url("https://user@i.scdn.co/image/1")))
    }

    @Test func appleScriptErrorsMeanSomething() {
        #expect(AutomationProblem(errorCode: -1743) == .denied)
        #expect(AutomationProblem(errorCode: -600) == .notRunning)
        #expect(AutomationProblem(errorCode: -1708) == .failed)
    }

    @Test func playingMusicIsTheQuietestWing() {
        let music = LiveActivity.nowPlaying(isPlaying: true)
        #expect(LiveActivityResolver.resolve([.download(name: "a", bytes: 1), music]) == .download(name: "a", bytes: 1))
        #expect(!music.isWide)
    }
}

struct CoverFilterTests {
    let one = utf8("cover 1"), two = utf8("cover 2")

    @Test func decodesACoverOnlyWhenItChanges() {
        var filter = CoverFilter()
        #expect(filter.receive(key: "A", data: one) == .show(one))
        #expect(filter.receive(key: "A", data: one) == .keep)
        #expect(filter.receive(key: "A", data: nil) == .keep)
        // Songs of one album share their cover.
        #expect(filter.receive(key: "B", data: one) == .keep)
        #expect(filter.receive(key: "B", data: two) == .show(two))
        #expect(filter.receive(key: "C", data: nil) == .clear)
        #expect(filter.receive(key: "C", data: two) == .show(two))
        filter.reset()
        #expect(filter.receive(key: "C", data: two) == .show(two))
    }
}
