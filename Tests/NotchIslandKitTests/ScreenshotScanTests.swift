import Testing
@testable import NotchIslandKit

struct ScreenshotScanTests {
    @Test func findsNewScreenCapturesOnly() {
        let dir = makeTemporaryDirectory()
        let shot = makeFile(named: "Screenshot 1.png", in: dir)
        markAsScreenCapture(shot)
        makeFile(named: "photo.png", in: dir)
        let hidden = makeFile(named: ".Screenshot 2.png", in: dir)
        markAsScreenCapture(hidden)

        let found = ScreenshotScan.newScreenshots(in: dir, excluding: [])
        #expect(found.map(\.lastPathComponent) == ["Screenshot 1.png"])
        #expect(ScreenshotScan.newScreenshots(in: dir, excluding: Set(found.map(\.path))).isEmpty)
        deleteFile(dir)
    }

    @Test func folderComesFromScreenshotSettings() {
        #expect(ScreenshotScan.folderPath(configured: nil, home: "/Users/me") == "/Users/me/Desktop")
        #expect(ScreenshotScan.folderPath(configured: "~/Pictures/Shots", home: "/Users/me") == "/Users/me/Pictures/Shots")
        #expect(ScreenshotScan.folderPath(configured: "/Volumes/Data/Shots/", home: "/Users/me") == "/Volumes/Data/Shots")
        #expect(ScreenshotScan.folderPath(configured: "  ", home: "/Users/me") == "/Users/me/Desktop")
    }
}

@MainActor
struct ScreenshotWatcherStartTests {
    @Test func startDoesNotWaitForThePermissionPrompt() {
        let dir = makeTemporaryDirectory()
        defer { deleteFile(dir) }
        let prompt = PromptedFolder()
        let watcher = ScreenshotWatcher(folder: dir, openFolder: prompt.open)

        watcher.start()
        #expect(!prompt.hasOpened)
        prompt.answer()
    }

    @Test func aScreenshotTakenDuringThePromptIsReportedOnceItIsAnswered() async throws {
        let dir = makeTemporaryDirectory()
        defer { deleteFile(dir) }
        markAsScreenCapture(makeFile(named: "Old.png", in: dir))
        let prompt = PromptedFolder()
        let watcher = ScreenshotWatcher(folder: dir, openFolder: prompt.open)
        var reported: [String] = []
        watcher.onScreenshot { reported.append($0.lastPathComponent) }

        watcher.start()
        markAsScreenCapture(makeFile(named: "During.png", in: dir))
        #expect(reported.isEmpty)
        prompt.answer()
        #expect(try await eventually { !reported.isEmpty })

        markAsScreenCapture(makeFile(named: "After.png", in: dir))
        #expect(try await eventually { reported.count > 1 })
        #expect(reported == ["During.png", "After.png"])
    }

    @Test func aRefusedFolderReportsNothing() async throws {
        let dir = makeTemporaryDirectory()
        markAsScreenCapture(makeFile(named: "Old.png", in: dir))
        setReadable(false, dir)
        defer {
            setReadable(true, dir)
            deleteFile(dir)
        }
        var refused = false
        let watcher = ScreenshotWatcher(folder: dir) { folder in
            do { return try FolderAccess.open(folder) } catch {
                Task { @MainActor in refused = true }
                throw error
            }
        }
        var reported = 0
        watcher.onScreenshot { _ in reported += 1 }

        watcher.start()
        #expect(try await eventually { refused })
        #expect(reported == 0)
    }
}
