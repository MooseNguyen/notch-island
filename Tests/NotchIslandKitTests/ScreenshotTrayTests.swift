import Testing
@testable import NotchIslandKit

struct ScreenshotTrayTests {
    @Test func screenshotsGoToTrayByDefault() {
        #expect(AppSettings(defaults: freshDefaults()).screenshotsToTray)
    }

    @Test func imagesGetAnImagePreview() {
        #expect(TrayPreview.isImage(path: "/Users/me/Desktop/Screenshot 2026-12-13 at 19.10.png"))
        #expect(TrayPreview.isImage(path: "/tmp/photo.JPG"))
        #expect(TrayPreview.isImage(path: "/tmp/report.pdf") == false)
        #expect(TrayPreview.isImage(path: "/tmp/no-extension") == false)
    }
}

struct WorldClockDefaultsTests {
    @Test func australiaIsTheDefaultSecondClock() {
        #expect(AppSettings(defaults: freshDefaults()).worldClocks == ["Asia/Ho_Chi_Minh", "Australia/Sydney", "America/New_York"])
    }
}
