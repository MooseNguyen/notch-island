import Testing
@testable import NotchIslandKit

struct HotKeyLabelTests {
    @Test func saysWhenTheShortcutIsTaken() {
        #expect(HotKey.toggleLabel(available: true) == "⌃⌥N")
        #expect(HotKey.toggleLabel(available: false) == "⌃⌥N (unavailable: used by another app)")
    }
}
