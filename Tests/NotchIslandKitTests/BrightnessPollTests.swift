import Testing
@testable import NotchIslandKit

@MainActor
struct BrightnessPollTests {
    @Test func aChangeWhileLockedShowsNothing() {
        var level: Float = 0.2
        let hud = HUDService(settings: AppSettings(defaults: freshDefaults()), screen: ScreenActivity(), readBrightness: { level })
        hud.setPolling(true)
        hud.setPolling(false)
        level = 0.8
        hud.setPolling(true)
        hud.pollBrightness()
        #expect(hud.visible == nil)
        level = 0.5
        hud.pollBrightness()
        #expect(hud.visible == .brightness(0.5))
    }
}
