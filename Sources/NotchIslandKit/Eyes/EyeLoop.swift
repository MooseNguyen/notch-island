import AppKit
import QuartzCore
import SwiftUI

/// The face's position in a looping motion, in SwiftUI terms: `dy` points down on screen,
/// `dx` to the right, and a positive angle turns clockwise.
struct EyePose: Equatable {
    var dy: CGFloat
    var degrees: CGFloat
    var dx: CGFloat = 0

    /// The same pose as a layer transform. `anchor` is the layer's anchor point (unit
    /// coordinates); the face turns around its middle either way.
    func transform(in size: CGSize, anchor: CGPoint = .zero, yAxisPointsDown: Bool) -> CGAffineTransform {
        let middle = CGPoint(x: size.width * (0.5 - anchor.x), y: size.height * (0.5 - anchor.y))
        let angle = degrees * .pi / 180 * (yAxisPointsDown ? 1 : -1)
        let shift = yAxisPointsDown ? dy : -dy
        return CGAffineTransform(translationX: -middle.x, y: -middle.y)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: middle.x + dx, y: middle.y + shift))
    }
}

struct EyeSwing: Equatable {
    let from: EyePose
    let to: EyePose
}

/// The face's looping motions: a slow rise and fall asleep, a hop when celebrating, a nod to
/// music, a quick head shake when a build fails, a slower one when something is removed.
enum EyeLoop: Equatable {
    case breathe, hop, nod, shake, refuse

    init?(mood: FaceMood) {
        switch mood {
        case .sleepy: self = .breathe
        case .celebrating: self = .hop
        case .grooving: self = .nod
        case .upset: self = .shake
        case .refusing: self = .refuse
        case .eating: self = .hop
        default: return nil
        }
    }

    var swing: EyeSwing {
        switch self {
        case .breathe: return EyeSwing(from: EyePose(dy: 0, degrees: 0), to: EyePose(dy: 1, degrees: 0))
        case .hop: return EyeSwing(from: EyePose(dy: 0, degrees: 0), to: EyePose(dy: -2.5, degrees: 0))
        case .nod: return EyeSwing(from: EyePose(dy: 0, degrees: -6), to: EyePose(dy: 0, degrees: 6))
        case .shake: return EyeSwing(from: EyePose(dy: 0, degrees: -4, dx: -2), to: EyePose(dy: 0, degrees: 4, dx: 2))
        case .refuse: return EyeSwing(from: EyePose(dy: 0, degrees: 0, dx: -3), to: EyePose(dy: 0, degrees: 0, dx: 3))
        }
    }

    /// One way; the motion then plays back.
    var duration: CFTimeInterval {
        switch self {
        case .breathe: return 1.6
        case .hop: return 0.22
        case .nod: return 0.42
        case .shake: return 0.09
        case .refuse: return 0.16
        }
    }

    /// Frames per second the motion needs to look smooth.
    var frameRate: Float {
        switch self {
        case .breathe: return 15
        case .nod: return 30
        case .hop, .shake, .refuse: return 60
        }
    }

    var timing: CAMediaTimingFunctionName {
        self == .hop ? .easeOut : .easeInEaseOut
    }
}

/// Shows `content` and plays `loop` on it with Core Animation, so the motion runs in the
/// render server: a SwiftUI `repeatForever` animation would lay out the whole notch on every
/// frame for as long as it runs (measured: about 7 % CPU while the face sleeps).
struct EyeLoopHost<Content: View>: NSViewRepresentable {
    let loop: EyeLoop?
    let content: Content

    func makeNSView(context: Context) -> EyeLoopView<Content> {
        EyeLoopView(rootView: content)
    }

    func updateNSView(_ view: EyeLoopView<Content>, context: Context) {
        view.hosting.rootView = content
        view.play(loop)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: EyeLoopView<Content>, context: Context) -> CGSize? {
        nsView.hosting.fittingSize
    }
}

final class EyeLoopView<Content: View>: NSView {
    let hosting: NSHostingView<Content>
    private var loop: EyeLoop?
    private var playedSize: CGSize = .zero
    private static var key: String { "eyeLoop" }

    init(rootView: Content) {
        hosting = NSHostingView(rootView: rootView)
        super.init(frame: .zero)
        wantsLayer = true
        hosting.wantsLayer = true
        addSubview(hosting)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        hosting.frame = bounds
        if bounds.size != playedSize { restart() }
    }

    func play(_ loop: EyeLoop?) {
        guard loop != self.loop else { return }
        self.loop = loop
        restart()
    }

    private func restart() {
        guard let layer = hosting.layer else { return }
        layer.removeAnimation(forKey: Self.key)
        playedSize = bounds.size
        guard let loop, bounds.width > 0, bounds.height > 0 else { return }
        let transform = { (pose: EyePose) in
            CATransform3DMakeAffineTransform(pose.transform(in: self.bounds.size, anchor: layer.anchorPoint, yAxisPointsDown: self.isFlipped))
        }
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = transform(loop.swing.from)
        animation.toValue = transform(loop.swing.to)
        animation.duration = loop.duration
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: loop.timing)
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: loop.frameRate / 2, maximum: loop.frameRate, preferred: loop.frameRate)
        layer.add(animation, forKey: Self.key)
    }
}
