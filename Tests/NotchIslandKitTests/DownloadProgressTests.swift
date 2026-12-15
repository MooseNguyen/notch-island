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
