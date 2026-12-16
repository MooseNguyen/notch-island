import Testing
@testable import NotchIslandKit

struct ClipboardClassifierTests {
    @Test func concealedTypeIgnored() {
        #expect(ClipboardClassifier.shouldIgnore(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        #expect(ClipboardClassifier.shouldIgnore(types: ["org.nspasteboard.TransientType"]))
        #expect(!ClipboardClassifier.shouldIgnore(types: ["public.utf8-plain-text"]))
    }

    @Test(arguments: [
        "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U",
        "ghp_aBcDeFgHiJkLmNoPqRsTuVwXyZ0123456789",
        "AKIAIOSFODNN7EXAMPLE",
        "sk-proj-abcdefghijklmnopqrstuvwxyz012345",
        "xoxb-1234567890-abcdefghijkl",
        "-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n-----END OPENSSH PRIVATE KEY-----",
        "4242 4242 4242 4242",
        "Zx9qP3mK7vT2wR8nL4bY6cH1jF5dG0sA",
    ])
    func sensitiveValues(_ text: String) {
        #expect(ClipboardClassifier.isSensitive(text))
    }

    @Test(arguments: [
        "Meeting moved to 3pm, see you there",
        "4242 4242 4242 4241",
        "https://example.com/some/long/path/without/secrets",
        "supercalifragilisticexpialidociouswordthing",
    ])
    func ordinaryValues(_ text: String) {
        #expect(!ClipboardClassifier.isSensitive(text))
    }
}

struct TextTransformTests {
    @Test func prettyAndMinifyJSON() {
        #expect(TextTransform.minifyJSON.apply("{ \"a\" : [1, 2] }") == "{\"a\":[1,2]}")
        #expect(TextTransform.prettyJSON.apply("{\"a\":1}") == "{\n  \"a\" : 1\n}")
        #expect(TextTransform.prettyJSON.apply("not json") == nil)
    }

    @Test func urlRoundTrip() {
        let encoded = TextTransform.urlEncode.apply("a b&c=d/é")
        #expect(encoded == "a%20b%26c%3Dd%2F%C3%A9")
        #expect(TextTransform.urlDecode.apply(encoded ?? "") == "a b&c=d/é")
    }

    @Test func base64RoundTrip() {
        #expect(TextTransform.base64Encode.apply("hello") == "aGVsbG8=")
        #expect(TextTransform.base64Decode.apply("aGVsbG8=") == "hello")
        #expect(TextTransform.base64Decode.apply("%%%") == nil)
    }
}

struct ClipboardHistoryTests {
    func text(_ value: String, at seconds: Double = 0, pinned: Bool = false, sensitive: Bool = false) -> ClipboardItem {
        ClipboardItem(content: .text(value), date: .init(timeIntervalSinceReferenceDate: seconds), pinned: pinned, sensitive: sensitive)
    }

    @Test func newestFirstAndDuplicatesMoveToTop() {
        var history = ClipboardHistory()
        history.insert(text("a"))
        history.insert(text("b"))
        history.insert(text("a", at: 5))
        #expect(history.items.map(\.preview) == ["a", "b"])
    }

    @Test func capsAtFortyKeepingPinned() {
        var history = ClipboardHistory()
        history.insert(text("pinned", pinned: true))
        for index in 0..<45 { history.insert(text("item \(index)")) }
        #expect(history.items.count == 40)
        #expect(history.items.first?.preview == "pinned")
        #expect(history.items[1].preview == "item 44")
    }

    @Test func pinnedStayOnTopInPinOrder() {
        var history = ClipboardHistory()
        let first = text("first"), second = text("second")
        history.insert(first)
        history.insert(second)
        history.insert(text("third"))
        history.togglePin(id: first.id)
        history.togglePin(id: second.id)
        history.insert(text("newest"))
        #expect(history.items.map(\.preview) == ["first", "second", "newest", "third"])
    }

    @Test func copyingAPinnedItemAgainKeepsItsPlace() {
        var history = ClipboardHistory()
        let first = text("first"), second = text("second")
        history.insert(first)
        history.insert(second)
        history.togglePin(id: first.id)
        history.togglePin(id: second.id)
        history.insert(text("other"))
        history.insert(text("second", at: 9))
        #expect(history.items.map(\.preview) == ["first", "second", "other"])
        #expect(history.items[1].pinned)
        #expect(history.items[1].date == .init(timeIntervalSinceReferenceDate: 9))
    }

    @Test func unpinningReturnsItToHistoryByDate() {
        var history = ClipboardHistory()
        let old = text("old", at: 1)
        history.insert(old)
        history.insert(text("middle", at: 2))
        history.insert(text("new", at: 3))
        history.togglePin(id: old.id)
        #expect(history.items.map(\.preview) == ["old", "new", "middle"])
        history.togglePin(id: old.id)
        #expect(history.items.map(\.preview) == ["new", "middle", "old"])
        #expect(!history.items[2].pinned)
    }

    @Test func savedPinsComeBackInTheSameOrder() {
        var history = ClipboardHistory()
        let a = text("a"), b = text("b")
        history.insert(a)
        history.insert(b)
        history.togglePin(id: a.id)
        history.togglePin(id: b.id)
        history.insert(text("loose"))
        let reloaded = ClipboardHistory(items: ClipboardHistory.persistable(history.items))
        #expect(reloaded.items.map(\.preview) == ["a", "b"])
    }

    @Test func sensitiveUnpinnedExpireAfterSixtySeconds() {
        var history = ClipboardHistory()
        history.insert(text("secret", at: 0, sensitive: true))
        history.insert(text("kept secret", at: 0, pinned: true, sensitive: true))
        history.insert(text("plain", at: 0))
        history.expire(now: .init(timeIntervalSinceReferenceDate: 59))
        #expect(history.items.count == 3)
        history.expire(now: .init(timeIntervalSinceReferenceDate: 61))
        #expect(history.items.map(\.preview).sorted() == ["kept secret", "plain"])
    }

    @Test func togglePinAndRemove() {
        var history = ClipboardHistory()
        let item = text("x")
        history.insert(item)
        history.togglePin(id: item.id)
        #expect(history.items.first?.pinned == true)
        history.remove(id: item.id)
        #expect(history.items.isEmpty)
    }

    @Test func oversizedTextRejected() {
        #expect(ClipboardHistory.accepts(text: String(repeating: "a", count: 200_001)) == false)
        #expect(ClipboardHistory.accepts(text: "   ") == false)
        #expect(ClipboardHistory.accepts(text: "ok") == true)
    }
}
