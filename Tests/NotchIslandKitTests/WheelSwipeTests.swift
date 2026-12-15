import Testing
@testable import NotchIslandKit

struct WheelSwipeTests {
    @Test func mouseWheelCanSwitchTabsAgainAfterAPause() {
        var acc = SwipeAccumulator()
        #expect(acc.feedWheel(deltaX: 30, deltaY: 0, time: 0) == .right)
        // Same burst of wheel clicks: still one tab.
        #expect(acc.feedWheel(deltaX: 30, deltaY: 0, time: 0.1) == nil)
        #expect(acc.feedWheel(deltaX: 30, deltaY: 0, time: 0.25) == nil)
        // After a pause the wheel counts as a new gesture.
        #expect(acc.feedWheel(deltaX: 30, deltaY: 0, time: 0.25 + SwipeAccumulator.wheelPause + 0.01) == .right)
    }

    @Test func smallWheelStepsStillAddUpWithinABurst() {
        var acc = SwipeAccumulator()
        #expect(acc.feedWheel(deltaX: 0, deltaY: 12, time: 0) == nil)
        #expect(acc.feedWheel(deltaX: 0, deltaY: 12, time: 0.05) == .up)
    }
}
