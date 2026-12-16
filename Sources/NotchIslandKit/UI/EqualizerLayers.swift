import AppKit
import QuartzCore
import SwiftUI

/// How the Now Playing bars move. Each bar rises and falls once per its own `speed` seconds.
enum EqualizerMotion {
    struct Bar: Equatable {
        let speed: Double
        var halfPeriod: CFTimeInterval { speed / 2 }
    }

    static let bars = [0.45, 0.32, 0.51, 0.38].map(Bar.init)
    static let low: CGFloat = 5
    static let high: CGFloat = 12
    static let paused: CGFloat = 3
    static let barWidth: CGFloat = 2.5
    static let spacing: CGFloat = 2
    static var width: CGFloat { CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * spacing }
    /// The bars move a few points; more frames would only keep the window server busy.
    static let frameRate: Float = 30
}

/// The bars as Core Animation layers: the bounce runs in the render server, so music playing
/// for hours costs the app nothing per frame (a TimelineView re-rendered them 15 times a second).
struct EqualizerLayers: NSViewRepresentable {
    let isPlaying: Bool

    func makeNSView(context: Context) -> EqualizerLayerView {
        EqualizerLayerView()
    }

    func updateNSView(_ view: EqualizerLayerView, context: Context) {
        view.isPlaying = isPlaying
    }
}

final class EqualizerLayerView: NSView {
    var isPlaying = false {
        didSet { if isPlaying != oldValue { needsLayout = true } }
    }
    private let bars: [CALayer] = EqualizerMotion.bars.map { _ in CALayer() }
    private static let key = "bounce"

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for bar in bars {
            bar.backgroundColor = NSColor.systemPink.cgColor
            bar.cornerRadius = EqualizerMotion.barWidth / 2
            layer?.addSublayer(bar)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, (bar, motion)) in zip(bars, EqualizerMotion.bars).enumerated() {
            let x = CGFloat(index) * (EqualizerMotion.barWidth + EqualizerMotion.spacing)
            bar.bounds = CGRect(x: 0, y: 0, width: EqualizerMotion.barWidth, height: isPlaying ? EqualizerMotion.low : EqualizerMotion.paused)
            bar.position = CGPoint(x: x + EqualizerMotion.barWidth / 2, y: bounds.midY)
            bar.removeAnimation(forKey: Self.key)
            if isPlaying { bar.add(Self.bounce(motion), forKey: Self.key) }
        }
        CATransaction.commit()
    }

    private static func bounce(_ bar: EqualizerMotion.Bar) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "bounds.size.height")
        animation.fromValue = EqualizerMotion.low
        animation.toValue = EqualizerMotion.high
        animation.duration = bar.halfPeriod
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.preferredFrameRateRange = CAFrameRateRange(
            minimum: EqualizerMotion.frameRate / 2, maximum: EqualizerMotion.frameRate, preferred: EqualizerMotion.frameRate
        )
        return animation
    }
}
