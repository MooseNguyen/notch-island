import AppKit
import QuartzCore
import SwiftUI

/// Geometry and timing of the level bars.
enum LevelWave {
    /// One bar per key step.
    static let count = LevelStep.count
    static let height: CGFloat = 18

    /// Bars spread over the whole width, the first and last touching its ends.
    static func barFrame(_ index: Int, width: CGFloat) -> (center: CGFloat, width: CGFloat) {
        let barWidth = min(max(width / CGFloat(count) * 0.45, 1), 4)
        let pitch = (width - barWidth) / CGFloat(count - 1)
        return (barWidth / 2 + CGFloat(index) * pitch, barWidth)
    }

    /// A crest stretches a bar by this much, then it falls back; tall bars by less, to fit the strip.
    static let maxCrest: CGFloat = 1.5

    static func crest(restHeight: CGFloat) -> CGFloat {
        min(maxCrest, height / restHeight)
    }

    static let period: CFTimeInterval = 0.45
    /// Each bar follows the one before it, which makes the crest travel to the right.
    static let delayPerBar: CFTimeInterval = 0.036
    /// The bars settle this long after the last change.
    static let settleDelay: TimeInterval = 0.7
    /// More frames would only keep the window server busy.
    static let frameRate: Float = 60

    /// How much of a bar is lit, 0...1; only the last lit bar can be partly lit (⇧⌥ steps).
    static func fill(bar index: Int, level: Float) -> CGFloat {
        CGFloat(min(max(level * Float(count) - Float(index), 0), 1))
    }

    /// The last bar with any light in it; nil at zero.
    static func head(level: Float) -> Int? {
        (0..<count).last { fill(bar: $0, level: level) > 0 }
    }

    /// Height at rest: lit bars swell gently toward the right, the last of them stands out,
    /// and the unlit ones behind it are all alike.
    static func restHeight(bar index: Int, level: Float) -> CGFloat {
        guard let head = head(level: level), index <= head else { return 9 }
        if index == head { return 15 }
        let progress = CGFloat(index) / CGFloat(count - 1)
        return 4.5 + 5.5 * progress + 1.2 * CGFloat(sin(Double(index) * 0.9))
    }
}

/// The bars as Core Animation layers, like `EqualizerLayers`: the wave costs the app nothing per frame.
struct LevelWaveBars: NSViewRepresentable {
    let level: Float
    let tint: NSColor
    /// Changes with every adjustment; each change starts or prolongs the wave.
    let pulse: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> LevelWaveView {
        LevelWaveView()
    }

    func updateNSView(_ view: LevelWaveView, context: Context) {
        view.update(level: level, tint: tint, pulse: pulse, moves: !reduceMotion)
    }
}

final class LevelWaveView: NSView {
    private let bars: [CALayer] = (0..<LevelWave.count).map { _ in CALayer() }
    private var level: Float = 0
    private var tint: NSColor = .white
    private var pulse: Int?
    private var moves = true
    private var waveWanted = false
    private var settleWork: DispatchWorkItem?
    private static let key = "wave"

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for bar in bars {
            layer?.addSublayer(bar)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    deinit { settleWork?.cancel() }

    func update(level: Float, tint: NSColor, pulse: Int, moves: Bool) {
        self.level = level
        self.tint = tint
        self.moves = moves
        if pulse != self.pulse {
            self.pulse = pulse
            waveWanted = moves
            scheduleSettle()
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let head = LevelWave.head(level: level)
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.15)
        for (index, bar) in bars.enumerated() {
            let fill = LevelWave.fill(bar: index, level: level)
            let frame = LevelWave.barFrame(index, width: bounds.width)
            bar.bounds = CGRect(x: 0, y: 0, width: frame.width, height: LevelWave.restHeight(bar: index, level: level))
            // The last lit bar marks the level, so it never looks unlit.
            bar.backgroundColor = tint.withAlphaComponent(0.22 + 0.78 * (index == head ? max(fill, 0.7) : fill)).cgColor
            CATransaction.setDisableActions(true)
            bar.cornerRadius = frame.width / 2
            bar.position = CGPoint(x: frame.center, y: bounds.midY)
            CATransaction.setDisableActions(false)
        }
        CATransaction.commit()
        if waveWanted { startWave() }
    }

    /// Leaves a running wave alone, so holding a key keeps it travelling instead of restarting it.
    private func startWave() {
        let now = CACurrentMediaTime()
        for (index, bar) in bars.enumerated() where bar.animation(forKey: Self.key) == nil {
            let animation = CABasicAnimation(keyPath: "transform.scale.y")
            animation.fromValue = 1
            animation.toValue = LevelWave.crest(restHeight: LevelWave.restHeight(bar: index, level: level))
            animation.duration = LevelWave.period / 2
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.beginTime = now + Double(index) * LevelWave.delayPerBar
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.preferredFrameRateRange = CAFrameRateRange(
                minimum: LevelWave.frameRate / 2, maximum: LevelWave.frameRate, preferred: LevelWave.frameRate
            )
            bar.add(animation, forKey: Self.key)
        }
    }

    private func scheduleSettle() {
        settleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.settle() }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LevelWave.settleDelay, execute: work)
    }

    /// Eases every bar from wherever the wave left it back to rest.
    private func settle() {
        waveWanted = false
        for bar in bars where bar.animation(forKey: Self.key) != nil {
            let animation = CABasicAnimation(keyPath: "transform.scale.y")
            animation.fromValue = bar.presentation()?.value(forKeyPath: "transform.scale.y") ?? 1
            animation.toValue = 1
            animation.duration = 0.25
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            // Same key: replaces the wave.
            bar.add(animation, forKey: Self.key)
        }
    }
}
