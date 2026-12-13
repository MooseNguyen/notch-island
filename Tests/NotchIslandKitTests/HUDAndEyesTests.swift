import CoreGraphics
import Testing
@testable import NotchIslandKit

struct ChangeFilterTests {
    @Test func firstSampleIsBaseline() {
        var filter = ChangeFilter(threshold: 0.002)
        #expect(filter.feed(0.5) == false)
    }

    @Test func ignoresTinyChange() {
        var filter = ChangeFilter(threshold: 0.002)
        _ = filter.feed(0.5)
        #expect(filter.feed(0.501) == false)
    }

    @Test func reportsRealChange() {
        var filter = ChangeFilter(threshold: 0.002)
        _ = filter.feed(0.5)
        #expect(filter.feed(0.55) == true)
    }

    @Test func gradualDriftNeverTriggers() {
        var filter = ChangeFilter(threshold: 0.03)
        var value: Float = 0.5
        _ = filter.feed(value)
        for _ in 0..<20 {
            value += 0.01
            #expect(filter.feed(value) == false)
        }
    }
}

struct EyeMathTests {
    @Test func pointerOnEyeGivesNoOffset() {
        let offset = EyeMath.pupilOffset(eye: CGPoint(x: 100, y: 100), pointer: CGPoint(x: 100, y: 100), maxRadius: 3)
        #expect(offset == .zero)
    }

    @Test func farPointerIsClampedToRadius() {
        let offset = EyeMath.pupilOffset(eye: .zero, pointer: CGPoint(x: 400, y: 0), maxRadius: 3)
        #expect(offset == CGVector(dx: 3, dy: 0))
    }

    @Test func pointsTowardPointer() {
        let offset = EyeMath.pupilOffset(eye: .zero, pointer: CGPoint(x: -300, y: -400), maxRadius: 5)
        #expect(abs(offset.dx - -3) < 0.0001)
        #expect(abs(offset.dy - -4) < 0.0001)
    }

    @Test func nearPointerMovesPartially() {
        let offset = EyeMath.pupilOffset(eye: .zero, pointer: CGPoint(x: 30, y: 0), maxRadius: 3)
        #expect(offset.dx > 0 && offset.dx < 3)
    }
}

struct HUDLayoutTests {
    @Test func hudBeatsActivityForWidth() {
        #expect(ClosedLayout.wingWidth(activity: .capture(.text), hudVisible: true) == 46)
    }
}
