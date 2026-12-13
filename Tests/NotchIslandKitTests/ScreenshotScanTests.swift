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
