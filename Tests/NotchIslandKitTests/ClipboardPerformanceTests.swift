import Testing
@testable import NotchIslandKit

struct ClipboardPerformanceTests {
    @Test func encodesCopiedImagesAsPNG() {
        #expect(isPNG(ClipboardImage.encodePNG(tiffImage(side: 4), maxBytes: ClipboardHistory.maxImageBytes)))
    }

    @Test func dropsImagesOverTheSizeCap() {
        #expect(ClipboardImage.encodePNG(tiffImage(side: 64), maxBytes: 10) == nil)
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
