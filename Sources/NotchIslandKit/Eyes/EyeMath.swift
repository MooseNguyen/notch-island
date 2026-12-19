import CoreGraphics

enum EyeMath {
    /// Distance (points) at which the pupil reaches the edge of the eye.
    static let reach: CGFloat = 120

    /// Pupil offset toward `pointer`, growing with distance up to `maxRadius`.
    /// Uses the coordinate orientation of its inputs.
    static func pupilOffset(eye: CGPoint, pointer: CGPoint, maxRadius: CGFloat) -> CGVector {
        let dx = pointer.x - eye.x
        let dy = pointer.y - eye.y
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance > 0 else { return .zero }
        let length = min(distance / reach, 1) * maxRadius
        return CGVector(dx: dx / distance * length, dy: dy / distance * length)
    }
}

/// Where both pupils look, in SwiftUI coordinates (y grows downward), snapped to quarter
/// points: most pointer moves don't change it, so the face isn't redrawn for them.
struct EyeGaze: Equatable {
    var left: CGSize
    var right: CGSize

    static let eyeSize = CGSize(width: 3, height: 4.6)
    static let gap: CGFloat = 10
    static let travel: CGFloat = 1.5
    static let step: CGFloat = 0.25
    /// The eyes sit this far above the middle of their band, which leaves room for the mouth.
    static let lift: CGFloat = 1.75
    static let ahead = EyeGaze(left: .zero, right: .zero)

    init(left: CGSize, right: CGSize) {
        self.left = left
        self.right = right
    }

    /// The eye band sits right under the notch, centred on the screen, open or closed.
    init(pointer: CGPoint, screen: CGRect, notchHeight: CGFloat) {
        func look(side: CGFloat) -> CGSize {
            let eye = CGPoint(
                x: screen.midX + side * (Self.eyeSize.width + Self.gap) / 2,
                y: screen.maxY - notchHeight - NotchMetrics.eyeBandHeight / 2 + Self.lift
            )
            let vector = EyeMath.pupilOffset(eye: eye, pointer: pointer, maxRadius: Self.travel)
            return CGSize(width: Self.snap(vector.dx), height: Self.snap(-vector.dy))
        }
        self.init(left: look(side: -1), right: look(side: 1))
    }

    private static func snap(_ value: CGFloat) -> CGFloat {
        (value / step).rounded() * step
    }
}
