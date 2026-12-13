import Testing
@testable import NotchIslandKit

struct TabToggleTests {
    @Test func enablingKeepsCanonicalOrder() {
        #expect(DockTab.toggling(.island, in: [.tray, .timer]) == [.island, .tray, .timer])
    }

    @Test func disablingRemovesTab() {
        #expect(DockTab.toggling(.tray, in: [.island, .tray]) == [.island])
    }

    @Test func lastTabCannotBeDisabled() {
        #expect(DockTab.toggling(.tray, in: [.tray]) == [.tray])
    }
}

struct SettingsClampTests {
    @Test func minutesOutsideRangeFallBack() {
        #expect(AppSettings.clampedMinutes(0, fallback: 25) == 25)
        #expect(AppSettings.clampedMinutes(500, fallback: 5) == 5)
        #expect(AppSettings.clampedMinutes(nil, fallback: 25) == 25)
        #expect(AppSettings.clampedMinutes(50, fallback: 25) == 50)
    }
}
