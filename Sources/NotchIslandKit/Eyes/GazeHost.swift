import AppKit
import QuartzCore
import SwiftUI

/// Shows one eye, slides it to where it looks and blinks it with Core Animation. It listens to the gaze
/// itself, so a pointer move never redraws the face: the render server does the in-between
/// frames, which is both smoother and cheaper than moving the eye in SwiftUI.
struct GazeHost<Content: View>: NSViewRepresentable {
    let model: NotchViewModel
    /// -1 for the left eye, 1 for the right one.
    let side: CGFloat
    /// A look of its own (a glance, a look to the side) instead of following the pointer.
    let fixedLook: CGSize?
    /// Counts blinks; the eye blinks once each time it changes.
    let blinks: Int
    let content: Content

    func makeNSView(context: Context) -> GazeView<Content> {
        GazeView(rootView: content, model: model, side: side)
    }

    func updateNSView(_ view: GazeView<Content>, context: Context) {
        view.hosting.rootView = content
        view.fixedLook = fixedLook
        view.blinks = blinks
    }
}

final class GazeView<Content: View>: NSView {
    let hosting: NSHostingView<Content>
    var fixedLook: CGSize? {
        didSet { if fixedLook != oldValue { look(duration: 0.3) } }
    }

    var blinks = 0 {
        didSet { if blinks != oldValue { blink() } }
    }

    private let model: NotchViewModel
    private let side: CGFloat
    private var shown: CGSize = .zero
    private static var key: String { "gaze" }
    /// Long enough to blend the steps of `EyeGaze` together, short enough to keep up.
    private static var followDuration: CFTimeInterval { 0.18 }

    init(rootView: Content, model: NotchViewModel, side: CGFloat) {
        hosting = NSHostingView(rootView: rootView)
        self.model = model
        self.side = side
        super.init(frame: .zero)
        wantsLayer = true
        hosting.wantsLayer = true
        addSubview(hosting)
        follow()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        hosting.frame = bounds
    }

    /// Looks where the pointer is, and again after each change (observation reports one only).
    private func follow() {
        withObservationTracking {
            _ = model.gaze
        } onChange: { [weak self] in
            // Called before the new value is set.
            DispatchQueue.main.async { self?.follow() }
        }
        look(duration: Self.followDuration)
    }

    private func look(duration: CFTimeInterval) {
        let target = fixedLook ?? (side < 0 ? model.gaze.left : model.gaze.right)
        guard target != shown, let layer = hosting.layer else { return }
        let current = layer.animation(forKey: Self.key) == nil
            ? translation(shown)
            : layer.presentation()?.value(forKeyPath: "transform.translation") as? CGSize ?? translation(shown)
        shown = target
        let animation = CABasicAnimation(keyPath: "transform.translation")
        animation.fromValue = current
        animation.toValue = translation(target)
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        // Kept in place when it ends: AppKit owns the layer's own transform.
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: Self.key)
    }

    /// On this view's layer, so it adds to the look on the one inside.
    private func blink() {
        guard let layer, bounds.height > 0 else { return }
        let offset = bounds.height * (0.5 - layer.anchorPoint.y)
        let closed = CATransform3DConcat(
            CATransform3DConcat(CATransform3DMakeTranslation(0, -offset, 0), CATransform3DMakeScale(1, 0.15, 1)),
            CATransform3DMakeTranslation(0, offset, 0)
        )
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = [CATransform3DIdentity, closed, closed, CATransform3DIdentity]
        animation.keyTimes = [0, 0.35, 0.5, 1]
        animation.duration = 0.26
        animation.timingFunctions = [.easeIn, .linear, .easeOut].map { CAMediaTimingFunction(name: $0) }
        layer.add(animation, forKey: "blink")
    }

    /// `EyeGaze` points down on screen; this view's layer may not.
    private func translation(_ look: CGSize) -> CGSize {
        CGSize(width: look.width, height: isFlipped ? look.height : -look.height)
    }
}
