import Testing
@testable import NotchIslandKit

struct TabToggleTests {
    @Test func enablingKeepsCanonicalOrder() {
        #expect(DockTab.toggling(.island, in: [.tray, .timer], order: DockTab.allCases) == [.island, .tray, .timer])
    }

    @Test func disablingRemovesTab() {
        #expect(DockTab.toggling(.tray, in: [.island, .tray], order: DockTab.allCases) == [.island])
    }

    @Test func lastTabCannotBeDisabled() {
        #expect(DockTab.toggling(.tray, in: [.tray], order: DockTab.allCases) == [.tray])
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

struct TabOrderTests {
    @Test func movingSwapsWithTheNeighbour() {
        #expect(DockTab.moving(.tray, by: -1, in: [.island, .tray, .timer]) == [.tray, .island, .timer])
        #expect(DockTab.moving(.tray, by: 1, in: [.island, .tray, .timer]) == [.island, .timer, .tray])
    }

    @Test func movingPastEitherEndChangesNothing() {
        #expect(DockTab.moving(.island, by: -1, in: [.island, .tray]) == [.island, .tray])
        #expect(DockTab.moving(.tray, by: 1, in: [.island, .tray]) == [.island, .tray])
    }

    @Test func completeOrderDropsDuplicatesAndPlacesMissingTabs() {
        // Music is missing: it goes after Tray, the tab before it by default, wherever Tray is.
        let saved: [DockTab] = [.tools, .tray, .tools, .island, .clipboard, .dev, .agents, .timer, .calendar]
        #expect(DockTab.completeOrder(saved) == [.tools, .tray, .music, .island, .clipboard, .dev, .agents, .timer, .calendar])
        #expect(DockTab.completeOrder([]) == DockTab.allCases)
    }

    @Test func orderSurvivesRelaunch() {
        let defaults = freshDefaults()
        let settings = AppSettings(defaults: defaults)
        settings.tabOrder = DockTab.allCases.reversed()
        #expect(settings.enabledTabs == DockTab.allCases.reversed())

        let relaunched = AppSettings(defaults: defaults)
        #expect(relaunched.tabOrder == DockTab.allCases.reversed())
        #expect(relaunched.enabledTabs == DockTab.allCases.reversed())
    }

    @Test func switchedOffTabStaysOffWhenMovedAndReturnsToItsPlace() {
        let settings = AppSettings(defaults: freshDefaults())
        settings.enabledTabs = DockTab.toggling(.tools, in: settings.enabledTabs, order: settings.tabOrder)
        settings.tabOrder = [.tools] + DockTab.allCases.filter { $0 != .tools }
        #expect(!settings.enabledTabs.contains(.tools))

        settings.enabledTabs = DockTab.toggling(.tools, in: settings.enabledTabs, order: settings.tabOrder)
        #expect(settings.enabledTabs == settings.tabOrder)
    }

    @Test func newTabJoinsACustomOrderAndStaysAfterRelaunch() {
        let defaults = freshDefaults()
        let beforeAgents = ["tools", "dev", "island", "clipboard", "tray", "music", "timer", "calendar"]
        defaults.set(beforeAgents, forKey: "tabOrder")
        defaults.set(beforeAgents, forKey: "enabledTabs")
        defaults.set(beforeAgents, forKey: "knownTabs")

        let expected: [DockTab] = [.tools, .dev, .agents, .island, .clipboard, .tray, .music, .timer, .calendar]
        #expect(AppSettings(defaults: defaults).enabledTabs == expected)
        #expect(AppSettings(defaults: defaults).enabledTabs == expected)
    }
}
