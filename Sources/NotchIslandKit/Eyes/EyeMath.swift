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
