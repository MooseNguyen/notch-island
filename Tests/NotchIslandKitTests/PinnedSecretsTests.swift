import Testing
@testable import NotchIslandKit

struct PinnedSecretsTests {
    let items = [
        ClipboardItem(content: .text("plain pinned"), date: date(0), pinned: true),
        ClipboardItem(content: .text("ghp_secret"), date: date(1), pinned: true, sensitive: true),
        ClipboardItem(content: .text("not pinned"), date: date(2)),
    ]

    @Test func sensitiveItemsNeverReachTheDisk() {
        #expect(ClipboardHistory.persistable(items).map(\.preview) == ["plain pinned"])
    }
}
