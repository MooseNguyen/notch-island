import CoreGraphics
import Testing
@testable import NotchIslandKit

struct MediaRemoteParserTests {
    let youtube = #"{"type":"data","diff":false,"payload":{"playbackRate":1,"album":"","elapsedTime":120.5,"timestamp":"2026-12-15T02:22:02Z","supportedCommands":[{"id":2,"name":"TogglePlayPause","enabled":true},{"id":3,"name":"Stop","enabled":true},{"id":4,"name":"NextTrack","enabled":false},{"id":24,"name":"SeekToPlaybackPosition","enabled":true}],"processIdentifier":12044,"bundleIdentifier":"com.microsoft.edgemac","title":"Restream","duration":600,"artist":"Channel","playing":true,"artworkData":"iVBORw0KGgo=","artworkMimeType":"image/png"}}"#

    @Test func readsATrackFromTheStream() throws {
        guard case .track(let track, let artwork) = MediaRemoteParser.update(line: utf8(youtube)) else {
            Issue.record("expected a track")
            return
        }
        #expect(track.appBundleID == "com.microsoft.edgemac")
        #expect(track.title == "Restream")
        #expect(track.artist == "Channel")
        #expect(track.album == nil)
        #expect(track.isPlaying)
        #expect(track.duration == 600)
        #expect(track.elapsed == 120.5)
        #expect(track.elapsedAt == utc(2026, 12, 15, 2, 22).addingTimeInterval(2))
        #expect(track.supportedCommands == [.togglePlayPause, .stop, .seek])
        #expect(artwork?.count == 8)
    }

    @Test func emptyPayloadMeansNothingPlays() {
        #expect(MediaRemoteParser.update(line: utf8(#"{"type":"data","diff":false,"payload":{}}"#)) == .nothing)
    }

    @Test func otherLinesAreIgnored() {
        #expect(MediaRemoteParser.update(line: utf8("garbage")) == nil)
        #expect(MediaRemoteParser.update(line: utf8(#"{"type":"other","payload":{}}"#)) == nil)
        #expect(MediaRemoteParser.update(line: utf8(#"{"type":"data","payload":{"playing":true}}"#)) == .nothing)
    }

    @Test func helperProcessesReportTheirParentApp() {
        let line = #"{"type":"data","payload":{"title":"Song","playing":false,"bundleIdentifier":"com.apple.WebKit.GPU","parentApplicationBundleIdentifier":"com.apple.Safari"}}"#
        guard case .track(let track, _) = MediaRemoteParser.update(line: utf8(line)) else {
            Issue.record("expected a track")
            return
        }
        #expect(track.appBundleID == "com.apple.Safari")
        #expect(!track.isPlaying)
    }
}

struct MediaCommandTests {
    @Test func commandIDsMatchMediaRemote() {
        #expect(MediaCommand.togglePlayPause.rawValue == 2)
        #expect(MediaCommand.stop.rawValue == 3)
        #expect(MediaCommand.nextTrack.rawValue == 4)
        #expect(MediaCommand.previousTrack.rawValue == 5)
        #expect(MediaCommand.seek.rawValue == 24)
    }

    @Test func adapterArguments() {
        #expect(MediaRemoteSource.arguments(sending: .nextTrack) == ["send", "4"])
        #expect(MediaRemoteSource.arguments(seekingTo: 12.5) == ["seek", "12500000"])
        #expect(MediaRemoteSource.arguments(seekingTo: -3) == ["seek", "0"])
    }

    @Test func unknownSupportMeansEverythingIsAllowed() {
        let track = NowPlayingTrack(player: .spotify, title: "A", artist: nil, album: nil, isPlaying: true)
        #expect(track.supports(.nextTrack))
        var limited = track
        limited.supportedCommands = [.togglePlayPause]
        #expect(!limited.supports(.nextTrack))
    }
}

struct PlaybackPositionTests {
    func track(playing: Bool) -> NowPlayingTrack {
        var track = NowPlayingTrack(player: .music, title: "A", artist: nil, album: nil, isPlaying: playing)
        track.duration = 200
        track.elapsed = 50
        track.elapsedAt = unixDate(1_000)
        return track
    }

    @Test func positionAdvancesOnlyWhilePlaying() {
        #expect(track(playing: true).position(at: unixDate(1_010)) == 60)
        #expect(track(playing: false).position(at: unixDate(1_010)) == 50)
    }

    @Test func positionStopsAtTheEnd() {
        #expect(track(playing: true).position(at: unixDate(2_000)) == 200)
    }

    @Test func timeLabels() {
        #expect(PlaybackTime.label(65) == "1:05")
        #expect(PlaybackTime.label(3_725) == "1:02:05")
        #expect(PlaybackTime.label(nil) == "--:--")
    }
}

struct MusicTabTests {
    @Test func musicTabSitsAfterTheTray() {
        #expect(DockTab.allCases == [.island, .clipboard, .tray, .music, .dev, .agents, .timer, .calendar, .tools])
        #expect(DockTab.music.title == "Music")
    }

    @Test func musicTabSize() {
        #expect(NotchMetrics.contentSize(for: .music, jsonExpanded: false, screenWidth: 1512) == CGSize(width: 860, height: 260))
    }
}

struct AirDropBoxCaptionTests {
    @Test func captions() {
        #expect(AirDropBoxCaption.text(names: [], dragging: false, trayCount: 0) == "Drop files here")
        #expect(AirDropBoxCaption.text(names: [], dragging: false, trayCount: 3) == "Drop files here, or click to send all")
        #expect(AirDropBoxCaption.text(names: ["photo.png"], dragging: true, trayCount: 0) == "photo.png")
        #expect(AirDropBoxCaption.text(names: ["a.png", "b.png"], dragging: true, trayCount: 0) == "2 files")
        #expect(AirDropBoxCaption.text(names: [], dragging: true, trayCount: 0) == "Release to send")
    }
}
