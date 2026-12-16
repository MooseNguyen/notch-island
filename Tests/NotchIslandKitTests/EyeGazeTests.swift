import CoreGraphics
import Observation
import Testing
@testable import NotchIslandKit

struct EyeGazeTests {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    func gaze(_ x: CGFloat, _ y: CGFloat) -> EyeGaze {
        EyeGaze(pointer: CGPoint(x: x, y: y), screen: screen, notchHeight: 32)
    }

    @Test func snapsToQuarterPoints() {
        let look = gaze(1100, 300)
        for value in [look.left.width, look.left.height, look.right.width, look.right.height] {
            #expect((value * 4).rounded() == value * 4)
        }
    }

    @Test func aTinyMoveFarAwayChangesNothing() {
        #expect(gaze(1400, 200) == gaze(1400.6, 200.3))
    }

    @Test func looksTowardThePointer() {
        let right = gaze(1500, 940)
        #expect(right.left.width > 0 && right.right.width > 0)
        // Screen coordinates grow upward, SwiftUI's downward: a pointer below looks down.
        let below = gaze(756, 100)
        #expect(below.left.height > 0)
    }

    @Test func staysWithinTheEye() {
        let far = gaze(0, 0)
        for offset in [far.left, far.right] {
            #expect((offset.width * offset.width + offset.height * offset.height).squareRoot() <= EyeGaze.travel + 0.2)
        }
    }
}

/// Set from an observation callback.
final class Flag: @unchecked Sendable {
    var isSet = false
}

struct PointerTrackingTests {
    /// True when reading `value` from `model` would be told about the next change.
    func notifies(_ model: NotchViewModel, read: @escaping (NotchViewModel) -> Void, after change: () -> Void) -> Bool {
        let changed = Flag()
        withObservationTracking { read(model) } onChange: { changed.isSet = true }
        change()
        return changed.isSet
    }

    @Test func theEyesHearOnlyRealChanges() {
        let model = NotchViewModel()
        model.trackPointer(CGPoint(x: 1400, y: 200), time: 10.2)
        #expect(!notifies(model, read: { _ = $0.gaze }) { model.trackPointer(CGPoint(x: 1400.5, y: 200.2), time: 10.4) })
        #expect(notifies(model, read: { _ = $0.gaze }) { model.trackPointer(CGPoint(x: 100, y: 900), time: 10.6) })
    }

    @Test func activityIsReportedAtMostOnceASecond() {
        let model = NotchViewModel()
        model.trackPointer(CGPoint(x: 10, y: 10), time: 20.1)
        #expect(!notifies(model, read: { _ = $0.pointerSecond }) { model.trackPointer(CGPoint(x: 900, y: 10), time: 20.9) })
        #expect(notifies(model, read: { _ = $0.pointerSecond }) { model.trackPointer(CGPoint(x: 10, y: 10), time: 21.0) })
    }
}
