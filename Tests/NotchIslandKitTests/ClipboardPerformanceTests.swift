import Testing
@testable import NotchIslandKit

struct ClipboardPerformanceTests {
    @Test func encodesCopiedImagesAsPNG() {
        #expect(isPNG(ClipboardImage.encodePNG(tiffImage(side: 4), maxBytes: ClipboardHistory.maxImageBytes)))
    }

    @Test func dropsImagesOverTheSizeCap() {
        #expect(ClipboardImage.encodePNG(tiffImage(side: 64), maxBytes: 10) == nil)
    }

    @Test func picturesAreShownAsSmallCopies() throws {
        let directory = makeTemporaryDirectory()
        let file = writePNG(solidImage(width: 800, height: 400), named: "wide.png", in: directory)
        let thumbnail = try #require(ClipboardImage.thumbnail(of: file, maxPixels: 320))
        #expect(thumbnail.width == 320)
        #expect(thumbnail.height == 160)
        #expect(ClipboardImage.thumbnail(of: makeFile(named: "broken.png", in: directory), maxPixels: 320) == nil)
    }

    @Test func accessibilityTextIsCapped() {
        let item = ClipboardItem(content: .text(longText(200_000)), date: date(0))
        #expect(item.accessibilityText.count <= ClipboardItem.accessibilityLimit + 1)
        #expect(item.accessibilityText.hasSuffix("…"))
        let short = ClipboardItem(content: .text("hello"), date: date(0))
        #expect(short.accessibilityText == "hello")
        let secret = ClipboardItem(content: .text("ghp_x"), date: date(0), sensitive: true)
        #expect(secret.accessibilityText == "Sensitive item")
    }
}
