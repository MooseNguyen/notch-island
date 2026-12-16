import Testing
@testable import NotchIslandKit

struct PlainTextTests {
    let plain = "public.utf8-plain-text"

    @Test func richTextBecomesPlain() {
        let decision = PlainText.decide(types: ["public.html", "public.rtf", plain], string: "Hello")
        #expect(decision == .replace(text: "Hello", markers: []))
    }

    @Test func plainTextIsLeftAlone() {
        #expect(PlainText.decide(types: [plain], string: "Hello") == .alreadyPlain)
        #expect(PlainText.decide(types: [plain, "public.utf16-external-plain-text", "NSStringPboardType"], string: "Hello") == .alreadyPlain)
    }

    @Test func nothingToDoWithoutText() {
        #expect(PlainText.decide(types: ["public.png"], string: nil) == .noText)
        #expect(PlainText.decide(types: [], string: nil) == .noText)
        // A copied file carries its name as text; that isn't text the user copied.
        #expect(PlainText.decide(types: ["public.file-url", plain], string: "report.pdf") == .noText)
    }

    @Test func secretMarkersAreKept() {
        let concealed = "org.nspasteboard.ConcealedType"
        let decision = PlainText.decide(types: ["public.rtf", plain, concealed], string: "pa55")
        #expect(decision == .replace(text: "pa55", markers: [concealed]))
        // Markers alone don't count as formatting.
        #expect(PlainText.decide(types: [plain, concealed], string: "pa55") == .alreadyPlain)
    }

    @Test func noticeWording() {
        #expect(PlainTextNotice.converted.message == "Plain text")
        #expect(PlainTextNotice.alreadyPlain.message == "Already plain")
        #expect(PlainTextNotice.noText.message == "No text")
    }
}

struct StripFormattingTests {
    let pasteboard = privatePasteboard()
    let activities = LiveActivityCenter()

    func service() -> ClipboardService {
        ClipboardService(activities: activities, settings: AppSettings(defaults: freshDefaults()), directory: makeTemporaryDirectory(), pasteboard: pasteboard)
    }

    @Test func richTextIsReplacedWithPlainText() {
        let clipboard = service()
        writeText("Hello", extraTypes: ["public.rtf", "public.html"], to: pasteboard)
        #expect(clipboard.stripFormatting() == .converted)
        // macOS also lists the legacy NSStringPboardType alias for plain text.
        #expect(pasteboardTypes(pasteboard).allSatisfy(PlainText.plainTypes.contains))
        #expect(pasteboardString(pasteboard) == "Hello")
        #expect(activities.current == .capture(.plainText(.converted)))
        #expect(clipboard.items.isEmpty)
    }

    @Test func aPasswordStaysMarked() {
        let clipboard = service()
        writeText("pa55", extraTypes: ["public.rtf", "org.nspasteboard.ConcealedType"], to: pasteboard)
        #expect(clipboard.stripFormatting() == .converted)
        let types = pasteboardTypes(pasteboard)
        #expect(types.contains("org.nspasteboard.ConcealedType"))
        #expect(!types.contains("public.rtf"))
    }

    @Test func plainTextIsNotRewritten() {
        let clipboard = service()
        writeText("Hello", extraTypes: [], to: pasteboard)
        let before = pasteboard.changeCount
        #expect(clipboard.stripFormatting() == .alreadyPlain)
        #expect(pasteboard.changeCount == before)
        #expect(activities.current == .capture(.plainText(.alreadyPlain)))
    }
}
