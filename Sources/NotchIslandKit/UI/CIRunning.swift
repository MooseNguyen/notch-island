import AppKit
import QuartzCore
import SwiftUI

/// In the wings, with the face off: "~3m" when the time left is known, else a hammer, with the count when several builds run.
struct CIRunningLabel: View {
    let count: Int
    let minutesLeft: Int?

    var body: some View {
        HStack(spacing: 3) {
            if let minutesLeft {
                Text(verbatim: "~" + String(minutesLeft) + "m")
            } else {
                // The spinning icon beside it already reads as "CI running".
                Image(systemName: "hammer.fill").accessibilityHidden(true)
                if count > 1 { Text(verbatim: String(count)) }
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.yellow)
        .monospacedDigit()
    }
}

/// Two arrows turning slowly while a build runs; still when Reduce Motion is on.
struct CIRunningIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SpinningSymbol(symbol: .build, isSpinning: !reduceMotion)
            .frame(width: 16, height: 16)
            .accessibilityElement()
            .accessibilityLabel("CI running")
    }
}

/// The icon as a Core Animation layer: it turns for minutes, and turning it in the render
/// server costs the app nothing per frame.
struct SpinningSymbol: NSViewRepresentable {
    let symbol: Symbol
    let isSpinning: Bool

    func makeNSView(context: Context) -> SpinningSymbolView {
        SpinningSymbolView(symbol: symbol)
    }

    func updateNSView(_ view: SpinningSymbolView, context: Context) {
        view.isSpinning = isSpinning
    }

    /// What turns, and how often it is redrawn: the icons are small, and more frames would only
    /// keep the window server busy.
    struct Symbol {
        let image: NSImage?
        let secondsPerTurn: CFTimeInterval
        let frameRate: Float

        static let build = Symbol(name: "arrow.triangle.2.circlepath", color: .systemYellow, secondsPerTurn: 2.4, frameRate: 30)
        /// Claude can work for hours, so this one turns slower on fewer frames.
        static let agents = Symbol(name: AgentsRunningIcon.symbol, color: .systemOrange, secondsPerTurn: 6, frameRate: 12)

        private init(name: String, color: NSColor, secondsPerTurn: CFTimeInterval, frameRate: Float) {
            image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(
                    NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
                        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
                )
            self.secondsPerTurn = secondsPerTurn
            self.frameRate = frameRate
        }
    }
}

final class SpinningSymbolView: NSView {
    var isSpinning = false {
        didSet { if isSpinning != oldValue { needsLayout = true } }
    }
    private let symbol: SpinningSymbol.Symbol
    private let icon = CALayer()
    private static let key = "spin"

    init(symbol: SpinningSymbol.Symbol) {
        self.symbol = symbol
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(icon)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let image = symbol.image else { return }
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        icon.contentsScale = scale
        icon.contents = image.layerContents(forContentsScale: scale)
        icon.bounds = CGRect(origin: .zero, size: image.size)
        icon.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
        updateSpin()
    }

    /// Leaves a turning icon alone, so a layout pass doesn't make it jump back.
    private func updateSpin() {
        guard isSpinning else { return icon.removeAnimation(forKey: Self.key) }
        guard icon.animation(forKey: Self.key) == nil else { return }
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = 0
        // Clockwise, the way the arrows point.
        animation.toValue = -2 * Double.pi
        animation.duration = symbol.secondsPerTurn
        animation.repeatCount = .infinity
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: symbol.frameRate / 2, maximum: symbol.frameRate, preferred: symbol.frameRate)
        icon.add(animation, forKey: Self.key)
    }
}
