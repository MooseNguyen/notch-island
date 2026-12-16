import CoreGraphics
import Testing
@testable import NotchIslandKit

struct RecognizedTextTests {
    func line(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat = 0.2, height: CGFloat = 0.05) -> RecognizedLine {
        RecognizedLine(text: text, box: CGRect(x: x, y: y, width: width, height: height))
    }

    @Test func readsTopToBottom() {
        let lines = [line("second", x: 0.1, y: 0.5), line("first", x: 0.1, y: 0.8), line("third", x: 0.1, y: 0.2)]
        #expect(RecognizedText.join(lines) == "first\nsecond\nthird")
    }

    @Test func wordsOnOneRowReadLeftToRight() {
        let lines = [line("World", x: 0.5, y: 0.51), line("Hello", x: 0.1, y: 0.5), line("Below", x: 0.1, y: 0.3)]
        #expect(RecognizedText.join(lines) == "Hello World\nBelow")
    }

    @Test func blankLinesAreDropped() {
        let lines = [line("  kept  ", x: 0.1, y: 0.8), line("   ", x: 0.1, y: 0.5)]
        #expect(RecognizedText.join(lines) == "kept")
    }

    @Test func nothingReadMeansNil() {
        #expect(RecognizedText.join([]) == nil)
        #expect(RecognizedText.join([line(" ", x: 0, y: 0)]) == nil)
    }
}

struct TextRecognizerTests {
    /// No "I" next to "l": in the system font they look alike, and OCR can't tell them apart.
    @Test func readsEnglish() async {
        let result = await TextRecognizer.recognize(renderText("Hello from the notch 2026"))
        #expect(result == .text("Hello from the notch 2026"))
    }

    @Test func readsVietnamese() async {
        guard case .text(let text) = await TextRecognizer.recognize(renderText("Xin chào Việt Nam")) else {
            Issue.record("No text read")
            return
        }
        #expect(text.contains("Việt Nam"))
    }

    @Test func aBlankImageHasNoText() async {
        #expect(await TextRecognizer.recognize(renderText("")) == .noText)
    }

    @Test func readsAnImageFile() async {
        let folder = makeTemporaryDirectory()
        let file = writePNG(renderText("Tray file 42"), named: "shot.png", in: folder)
        #expect(await TextRecognizer.recognize(fileAt: file) == .text("Tray file 42"))
    }

    @Test func refusesFilesThatAreNotImages() async {
        let folder = makeTemporaryDirectory()
        let file = makeFile(named: "notes.txt", in: folder)
        #expect(await TextRecognizer.recognize(fileAt: file) == .failed)
    }

    @Test func refusesFilesThatAreTooBig() async {
        let folder = makeTemporaryDirectory()
        let file = writePNG(renderText("Big"), named: "big.png", in: folder)
        #expect(await TextRecognizer.recognize(fileAt: file, maxBytes: 100) == .failed)
        #expect(TextRecognizer.maxFileBytes == 50 * 1024 * 1024)
    }
}

struct ClipboardRecognizedTextTests {
    let pasteboard = privatePasteboard()

    func service() -> ClipboardService {
        let settings = AppSettings(defaults: freshDefaults())
        settings.captureAnimationsEnabled = false
        return ClipboardService(activities: LiveActivityCenter(), settings: settings, directory: makeTemporaryDirectory(), pasteboard: pasteboard)
    }

    @Test func copiedTextBecomesANewHistoryItem() {
        let clipboard = service()
        clipboard.copyRecognized("Invoice 2026-12")
        #expect(pasteboardString(pasteboard) == "Invoice 2026-12")
        #expect(clipboard.items.first?.text == "Invoice 2026-12")
        #expect(clipboard.items.count == 1)
    }

    @Test func secretsAreStillMasked() {
        let clipboard = service()
        clipboard.copyRecognized("ghp_" + String(repeating: "a", count: 36))
        #expect(clipboard.items.first?.sensitive == true)
    }

    @Test func pausedHistoryOnlyCopies() {
        let clipboard = service()
        clipboard.isRecording = false
        clipboard.copyRecognized("not kept")
        #expect(pasteboardString(pasteboard) == "not kept")
        #expect(clipboard.items.isEmpty)
    }
}

struct TextGrabStatusTests {
    @Test func followsTheResult() {
        #expect(TextGrabStatus(.text("x")) == .copied)
        #expect(TextGrabStatus(.noText) == .noText)
        #expect(TextGrabStatus(.failed) == .failed)
    }

    @Test func saysWhatHappened() {
        #expect(TextGrabStatus.reading.message == "Reading…")
        #expect(TextGrabStatus.copied.message == "Text copied")
        #expect(TextGrabStatus.noText.message == "No text found")
        #expect(TextGrabStatus.failed.message == "Couldn't read this image")
    }

    @Test func staysUpLongEnoughToRead() {
        #expect(TextGrabStatus.displaySeconds == 3)
    }
}
