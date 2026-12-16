import Testing
@testable import NotchIslandKit

struct NotchInteractionTests {
    @Test func hoverIntoClosedNotchSchedulesOpen() {
        #expect(NotchInteraction.hoverAction(inside: true, isOpen: false) == .scheduleOpen(0.05))
    }

    @Test func leavingOpenNotchSchedulesClose() {
        #expect(NotchInteraction.hoverAction(inside: false, isOpen: true) == .scheduleClose(0.15))
    }

    @Test func returningToOpenNotchCancelsClose() {
        #expect(NotchInteraction.hoverAction(inside: true, isOpen: true) == .cancel)
    }

    @Test func leavingClosedNotchCancelsPendingOpen() {
        #expect(NotchInteraction.hoverAction(inside: false, isOpen: false) == .cancel)
    }

    @Test func swipeDownPastThresholdOpens() {
        var acc = SwipeAccumulator()
        #expect(acc.feed(deltaX: 0, deltaY: -10) == nil)
        #expect(acc.feed(deltaX: 0, deltaY: -15) == .down)
    }

    @Test func swipeResetsAfterFiring() {
        var acc = SwipeAccumulator()
        _ = acc.feed(deltaX: 0, deltaY: -30)
        #expect(acc.feed(deltaX: 0, deltaY: -5) == nil)
    }

    @Test func oneDirectionPerGesture() {
        var acc = SwipeAccumulator()
        #expect(acc.feed(deltaX: 30, deltaY: 0) == .right)
        #expect(acc.feed(deltaX: 60, deltaY: 0) == nil)
        acc.reset()
        #expect(acc.feed(deltaX: 30, deltaY: 0) == .right)
    }

    @Test func horizontalSwipeDetected() {
        var acc = SwipeAccumulator()
        #expect(acc.feed(deltaX: 25, deltaY: 2) == .right)
    }
}
