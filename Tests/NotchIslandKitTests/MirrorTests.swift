import CoreGraphics
import Testing
@testable import NotchIslandKit

struct MirrorTests {
    @Test func aSavedMirrorTabIsDropped() {
        let defaults = freshDefaults()
        defaults.set(["island", "mirror", "dev"], forKey: "enabledTabs")
        defaults.set(["island", "clipboard", "tray", "dev", "timer", "calendar", "mirror", "tools"], forKey: "knownTabs")
        #expect(AppSettings(defaults: defaults).enabledTabs == [.island, .music, .dev, .agents])
    }

    @Test func cameraAccessStates() {
        #expect(CameraAccess(rawStatus: 3) == .granted)      // authorized
        #expect(CameraAccess(rawStatus: 0) == .notDetermined)
        #expect(CameraAccess(rawStatus: 1) == .denied)       // restricted
        #expect(CameraAccess(rawStatus: 2) == .denied)
    }

    @Test func cameraRunsOnlyWhileVisibleAndAllowed() {
        #expect(CameraAccess.granted.shouldRun(visible: true))
        #expect(!CameraAccess.granted.shouldRun(visible: false))
        #expect(!CameraAccess.denied.shouldRun(visible: true))
        #expect(!CameraAccess.notDetermined.shouldRun(visible: true))
    }
}
