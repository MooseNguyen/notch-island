import CoreGraphics
import Testing
@testable import NotchIslandKit

struct MultiDisplayTests {
    // Built-in notched display on the left, an external one to its right.
    let frames = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 1512, y: 0, width: 2560, height: 1440)]

    @Test func everyDisplayWhenEnabled() {
        #expect(NotchMetrics.targetScreenIndices(safeAreaTops: [32, 0], allDisplays: true) == [0, 1])
    }

    @Test func onlyTheNotchedOrPrimaryDisplayOtherwise() {
        #expect(NotchMetrics.targetScreenIndices(safeAreaTops: [0, 32], allDisplays: false) == [1])
        #expect(NotchMetrics.targetScreenIndices(safeAreaTops: [0, 0], allDisplays: false) == [0])
        #expect(NotchMetrics.targetScreenIndices(safeAreaTops: [], allDisplays: true).isEmpty)
    }

    @Test func hotkeyOpensTheDisplayUnderThePointer() {
        #expect(NotchMetrics.screenIndex(containing: CGPoint(x: 2000, y: 700), frames: frames) == 1)
        #expect(NotchMetrics.screenIndex(containing: CGPoint(x: 100, y: 100), frames: frames) == 0)
        #expect(NotchMetrics.screenIndex(containing: CGPoint(x: -50, y: -50), frames: frames) == nil)
    }

    @Test func settingDefaultsOn() {
        let defaults = freshDefaults()
        let settings = AppSettings(defaults: defaults)
        #expect(settings.showOnAllDisplays)
        settings.showOnAllDisplays = false
        #expect(AppSettings(defaults: defaults).showOnAllDisplays == false)
    }
}

struct ViewerCountTests {
    @Test func staysVisibleUntilTheLastViewerLeaves() {
        var viewers = ViewerCount()
        #expect(viewers.set(true) == .started)
        #expect(viewers.set(true) == .unchanged)   // the same tab opened on a second display
        #expect(viewers.set(false) == .unchanged)  // one display closes it
        #expect(viewers.set(false) == .stopped)
    }

    @Test func extraLeavesAreIgnored() {
        var viewers = ViewerCount()
        #expect(viewers.set(false) == .unchanged)
        #expect(viewers.set(true) == .started)
    }
}
