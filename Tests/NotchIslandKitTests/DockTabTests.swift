import Testing
@testable import NotchIslandKit

struct DockTabTests {
    @Test func cycleWrapsFromLastToFirst() {
        let tabs: [DockTab] = [.island, .clipboard, .timer]
        #expect(DockTab.cycle(from: .timer, by: 1, within: tabs) == .island)
        #expect(DockTab.cycle(from: .island, by: -1, within: tabs) == .timer)
    }

    @Test func cycleFromDisabledTabStartsAtFirst() {
        #expect(DockTab.cycle(from: .tools, by: 1, within: [.island, .tray]) == .island)
    }

    @Test func cycleWithNoTabsKeepsCurrent() {
        #expect(DockTab.cycle(from: .tray, by: 1, within: []) == .tray)
    }

    @Test func decodeKnownSkipsUnknownValues() {
        #expect(DockTab.decodeKnown(["island", "pet", "tray"]) == [.island, .tray])
    }
}
