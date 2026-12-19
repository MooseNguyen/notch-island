import Testing
@testable import NotchIslandKit

struct ClipboardExpiryTests {
    func item(_ text: String, at seconds: Double, pinned: Bool = false, sensitive: Bool = true) -> ClipboardItem {
        ClipboardItem(content: .text(text), date: date(seconds), pinned: pinned, sensitive: sensitive)
    }

    @Test func nextExpiryIsTheOldestLooseSecret() {
        var history = ClipboardHistory()
        history.insert(item("plain", at: 0, sensitive: false))
        history.insert(item("pinned", at: 0, pinned: true))
        #expect(history.nextExpiry == nil)
        history.insert(item("older", at: 5))
        history.insert(item("newer", at: 10))
        #expect(history.nextExpiry == date(65))
    }

    @Test func aSecretExpiresExactlyOnTime() {
        var history = ClipboardHistory()
        history.insert(item("secret", at: 0))
        history.expire(now: date(60))
        #expect(history.items.isEmpty)
    }
}

@MainActor
struct ClipboardPollingTests {
    /// Looks like an access token, so it counts as a secret.
    private static let secret = "ghp_aBcDeFgHiJkLmNoPqRsTuVwXyZ0123456789"

    private let screen = ScreenActivity()
    private let pasteboard = privatePasteboard()
    private let directory = makeTemporaryDirectory()
    private let clock = TestClock()
    private let clipboard: ClipboardService

    init() {
        clipboard = ClipboardService(activities: LiveActivityCenter(), settings: AppSettings(defaults: freshDefaults()), screen: screen,
                                     directory: directory, pasteboard: pasteboard, now: { [clock] in clock.now })
        clipboard.start()
    }

    @Test func lockingStopsPollingButNotExpiry() {
        clipboard.copyRecognized(Self.secret)
        #expect(clipboard.isPolling)
        screen.handle(.locked)
        #expect(!clipboard.isPolling)
        #expect(clipboard.secretExpiry != nil)
        screen.handle(.unlocked)
        #expect(clipboard.isPolling)
    }

    @Test func unlockingRemovesSecretsThatExpired() {
        clipboard.copyRecognized(Self.secret)
        screen.handle(.locked)
        clock.now = secondsFromNow(61)
        screen.handle(.unlocked)
        #expect(clipboard.items.isEmpty)
        #expect(clipboard.secretExpiry == nil)
    }

    @Test func wakingToTheLockScreenRemovesSecretsThatExpired() {
        clipboard.copyRecognized(Self.secret)
        screen.handle(.locked)
        screen.handle(.slept)
        clock.now = secondsFromNow(61)
        screen.handle(.woke)
        #expect(clipboard.items.isEmpty)
        #expect(!clipboard.isPolling)
    }

    @Test func aCopyMadeWhileLockedIsRecordedOnce() {
        screen.handle(.locked)
        writeText("copied", extraTypes: [], to: pasteboard)
        screen.handle(.unlocked)
        #expect(clipboard.items.map(\.preview) == ["copied"])
    }

    @Test func aCopyMadeWhilePausedAndLockedIsNotRecorded() {
        clipboard.isRecording = false
        screen.handle(.locked)
        writeText("copied", extraTypes: [], to: pasteboard)
        screen.handle(.unlocked)
        clipboard.isRecording = true
        screen.handle(.locked)
        screen.handle(.unlocked)
        #expect(clipboard.items.isEmpty)
    }

    @Test func anUnpinnedCopyDoesNotRewriteThePins() throws {
        let file = directory.appendingPathComponent("pinned.json")
        clipboard.copyRecognized("A")
        clipboard.togglePin(try #require(clipboard.items.first))
        #expect(readText(file) != nil)
        deleteFile(file)
        clipboard.copyRecognized("B")
        #expect(readText(file) == nil)
        clipboard.togglePin(try #require(clipboard.items.first))
        #expect(readText(file) != nil)
    }
}
