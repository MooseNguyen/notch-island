import CoreGraphics
import Testing
@testable import NotchIslandKit

struct EyeLoopTests {
    @Test func onlyMovingMoodsLoop() {
        #expect(EyeLoop(mood: .sleepy) == .breathe)
        #expect(EyeLoop(mood: .celebrating) == .hop)
        #expect(EyeLoop(mood: .grooving) == .nod)
        for mood in [FaceMood.neutral, .happy, .surprised, .wink, .determined, .tired, .charged, .alert, .waiting] {
            #expect(EyeLoop(mood: mood) == nil)
        }
    }

    @Test func keepsTheOriginalMotion() {
        #expect(EyeLoop.breathe.swing == EyeSwing(from: EyePose(dy: 0, degrees: 0), to: EyePose(dy: 1, degrees: 0)))
        #expect(EyeLoop.hop.swing == EyeSwing(from: EyePose(dy: 0, degrees: 0), to: EyePose(dy: -2.5, degrees: 0)))
        #expect(EyeLoop.nod.swing == EyeSwing(from: EyePose(dy: 0, degrees: -6), to: EyePose(dy: 0, degrees: 6)))
        #expect(EyeLoop.breathe.duration == 1.6)
        #expect(EyeLoop.hop.duration == 0.22)
        #expect(EyeLoop.nod.duration == 0.42)
    }

    /// The motions move a point or two; at full ProMotion rate the window server would redraw
    /// the notch (and the menu bar's blur under it) 120 times a second for nothing.
    @Test func playsAtTheFrameRateItNeeds() {
        #expect(EyeLoop.breathe.frameRate == 15)
        #expect(EyeLoop.nod.frameRate == 30)
        #expect(EyeLoop.hop.frameRate == 60)
    }

    @Test func movesDownOnScreenWhateverTheLayerOrientation() {
        let size = CGSize(width: 40, height: 18)
        let yUp = EyePose(dy: 2, degrees: 0).transform(in: size, yAxisPointsDown: false)
        let yDown = EyePose(dy: 2, degrees: 0).transform(in: size, yAxisPointsDown: true)
        #expect(CGPoint.zero.applying(yUp).y == -2)
        #expect(CGPoint.zero.applying(yDown).y == 2)
    }

    @Test func turnsAroundTheMiddle() {
        let size = CGSize(width: 40, height: 18)
        let middle = CGPoint(x: 20, y: 9)
        let turned = middle.applying(EyePose(dy: 0, degrees: 6).transform(in: size, yAxisPointsDown: false))
        #expect(abs(turned.x - 20) < 0.0001 && abs(turned.y - 9) < 0.0001)
    }

    @Test func turnsClockwiseOnScreenLikeSwiftUI() {
        let size = CGSize(width: 40, height: 18)
        // The right end of the face moves down on screen for a positive angle.
        let right = CGPoint(x: 40, y: 9)
        let yUp = right.applying(EyePose(dy: 0, degrees: 6).transform(in: size, yAxisPointsDown: false))
        let yDown = right.applying(EyePose(dy: 0, degrees: 6).transform(in: size, yAxisPointsDown: true))
        #expect(yUp.y < 9)
        #expect(yDown.y > 9)
    }

    @Test func restingIsIdentity() {
        #expect(EyePose(dy: 0, degrees: 0).transform(in: CGSize(width: 40, height: 18), yAxisPointsDown: false).isIdentity)
    }
}

struct EqualizerMotionTests {
    @Test func fourBarsAtTheirOwnPace() {
        // Each bar rises and falls once per `speed` seconds, as |sin| did before.
        #expect(EqualizerMotion.bars.map(\.halfPeriod) == [0.225, 0.16, 0.255, 0.19])
    }

    @Test func barHeights() {
        #expect(EqualizerMotion.low == 5)
        #expect(EqualizerMotion.high == 12)
        #expect(EqualizerMotion.paused == 3)
    }

    @Test func thirtyFramesASecondIsEnough() {
        #expect(EqualizerMotion.frameRate == 30)
    }
}
