import Testing
@testable import NotchIslandKit

struct LiveActivityResolverTests {
    let capture = LiveActivity.capture(.text)
    let power = LiveActivity.power(charging: true, percent: 80)
    let meeting = LiveActivity.meeting(title: "Standup", startsIn: 300)
    let pomodoro = LiveActivity.pomodoro(isFocus: true, remaining: 600)
    let download = LiveActivity.download(name: "a.zip", bytes: 1_000)

    @Test func priorityOrder() {
        #expect(LiveActivityResolver.resolve([download, pomodoro, meeting, power, capture]) == capture)
        #expect(LiveActivityResolver.resolve([download, pomodoro, meeting, power]) == power)
        #expect(LiveActivityResolver.resolve([download, pomodoro, meeting]) == meeting)
        #expect(LiveActivityResolver.resolve([download, pomodoro]) == pomodoro)
        #expect(LiveActivityResolver.resolve([download]) == download)
    }

    @Test func emptyResolvesToNil() {
        #expect(LiveActivityResolver.resolve([]) == nil)
    }

    @Test func onlyCaptureIsWide() {
        #expect(capture.isWide)
        #expect(![power, meeting, pomodoro, download].contains { $0.isWide })
    }

    @Test func captureDisplayDurations() {
        #expect(CaptureKind.text.displaySeconds == 2.4)
        #expect(CaptureKind.screenshot.displaySeconds == 3.2)
    }
}

struct ClosedLayoutTests {
    @Test func wingWidths() {
        #expect(ClosedLayout.wingWidth(activity: .capture(.image), hudVisible: false) == 72)
        #expect(ClosedLayout.wingWidth(activity: .power(charging: false, percent: 10), hudVisible: false) == 46)
        #expect(ClosedLayout.wingWidth(activity: nil, hudVisible: true) == 46)
        #expect(ClosedLayout.wingWidth(activity: nil, hudVisible: false) == 0)
    }

    @Test func aRunningBuildSitsBesideTheFace() {
        let running = LiveActivity.ciRunning(count: 1, minutesLeft: 3)
        #expect(ClosedLayout.sitsBesideFace(running, eyesEnabled: true))
        #expect(ClosedLayout.wingActivity(running, eyesEnabled: true) == nil)
    }

    @Test func aRunningBuildUsesTheWingsWithoutTheFace() {
        let running = LiveActivity.ciRunning(count: 1)
        #expect(!ClosedLayout.sitsBesideFace(running, eyesEnabled: false))
        #expect(ClosedLayout.wingActivity(running, eyesEnabled: false) == running)
    }

    @Test func otherActivitiesStayInTheWings() {
        for activity in [LiveActivity.ciFailed(repo: "a", count: 1), .ciPassed(repo: "a", count: 1), .nowPlaying(isPlaying: true)] {
            #expect(ClosedLayout.wingActivity(activity, eyesEnabled: true) == activity)
        }
        #expect(!ClosedLayout.sitsBesideFace(nil, eyesEnabled: true))
    }
}

struct PowerSnapshotTests {
    @Test func parsesACPower() {
        let info: [String: Any] = ["Power Source State": "AC Power", "Current Capacity": 64, "Max Capacity": 100, "Is Charging": true]
        #expect(PowerSnapshot(description: info) == PowerSnapshot(percent: 64, onAC: true, isCharging: true))
    }

    @Test func parsesBatteryWithNonPercentCapacity() {
        let info: [String: Any] = ["Power Source State": "Battery Power", "Current Capacity": 2500, "Max Capacity": 5000]
        #expect(PowerSnapshot(description: info) == PowerSnapshot(percent: 50, onAC: false, isCharging: false))
    }

    @Test func missingCapacityIsNil() {
        #expect(PowerSnapshot(description: ["Power Source State": "AC Power"]) == nil)
    }
}

struct DownloadScanTests {
    @Test func picksPartialDownloadsOnly() {
        let names = ["report.pdf", "movie.mp4.crdownload", "song.mp3.download", "x.part", ".hidden.crdownload"]
        #expect(DownloadScan.partialNames(in: names) == ["movie.mp4.crdownload", "song.mp3.download", "x.part"])
    }

    @Test func displayNameStripsPartialExtension() {
        #expect(DownloadScan.displayName("movie.mp4.crdownload") == "movie.mp4")
    }
}

struct WingFormatTests {
    @Test func clockRoundsUpToWholeSeconds() {
        #expect(WingFormat.clock(1500) == "25:00")
        #expect(WingFormat.clock(59.2) == "1:00")
        #expect(WingFormat.clock(-3) == "0:00")
    }

    @Test func startsInMinutesOrNow() {
        #expect(WingFormat.startsIn(290) == "5m")
        #expect(WingFormat.startsIn(20) == "now")
    }
}
