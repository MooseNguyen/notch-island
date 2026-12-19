import Testing
@testable import NotchIslandKit

struct DownloadProgressTests {
    @Test func safariReportsAFraction() {
        #expect(SafariDownload.fraction(infoPlist: safariDownloadInfo(soFar: 25, total: 100)) == 0.25)
    }

    @Test func unknownTotalHasNoFraction() {
        #expect(SafariDownload.fraction(infoPlist: safariDownloadInfo(soFar: 25, total: nil)) == nil)
        #expect(SafariDownload.fraction(infoPlist: safariDownloadInfo(soFar: 25, total: 0)) == nil)
        #expect(SafariDownload.fraction(infoPlist: garbageData()) == nil)
    }

    @Test func fractionIsClamped() {
        #expect(SafariDownload.fraction(infoPlist: safariDownloadInfo(soFar: 150, total: 100)) == 1)
    }

    @Test func wingShowsPercentWhenKnownElseSize() {
        #expect(WingFormat.download(bytes: 5_000_000, fraction: 0.426) == "42%")
        #expect(WingFormat.download(bytes: 5_000_000, fraction: nil) == "5 MB")
    }
}

@MainActor
struct DownloadWatcherStartTests {
    @Test func startDoesNotWaitForThePermissionPrompt() async throws {
        let dir = makeTemporaryDirectory()
        defer { deleteFile(dir) }
        makeFile(named: "movie.mp4.crdownload", in: dir)
        let activities = LiveActivityCenter()
        let prompt = PromptedFolder()
        let watcher = DownloadWatcher(activities: activities, directory: dir, openFolder: prompt.open)

        watcher.start()
        #expect(!prompt.hasOpened)
        #expect(activities.current == nil)
        prompt.answer()
        // A download already under way shows once the prompt is answered.
        #expect(try await eventually { activities.current == .download(name: "movie.mp4", bytes: 1, fraction: nil) })
    }
}
