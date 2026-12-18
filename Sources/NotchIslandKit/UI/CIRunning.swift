import AppKit
import QuartzCore
import SwiftUI

/// A running CI build at the two ends of the eye band, level with the face.
struct CIRunningBand: View {
    let count: Int
    let minutesLeft: Int?

    var body: some View {
        HStack(spacing: 0) {
            CIRunningIcon()
            Spacer()
            CIRunningLabel(count: count, minutesLeft: minutesLeft)
        }
        // Clear of the notch's rounded bottom corners.
        .padding(.horizontal, 14)
        .accessibilityElement(children: .combine)
    }
}

/// "~3m" when the time left is known, else a hammer, with the count when several builds run.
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
        SpinningSymbol(isSpinning: !reduceMotion)
            .frame(width: 16, height: 16)
            .accessibilityElement()
            .accessibilityLabel("CI running")
    }
}

/// The icon as a Core Animation layer: a build runs for minutes, and turning it in the render
/// server costs the app nothing per frame.
private struct SpinningSymbol: NSViewRepresentable {
    let isSpinning: Bool

    func makeNSView(context: Context) -> SpinningSymbolView {
        SpinningSymbolView()
    }

    func updateNSView(_ view: SpinningSymbolView, context: Context) {
        view.isSpinning = isSpinning
    }
}

final class SpinningSymbolView: NSView {
    var isSpinning = false {
        didSet { if isSpinning != oldValue { needsLayout = true } }
    }
    private let symbol = CALayer()
    private static let key = "spin"
    private static let secondsPerTurn: CFTimeInterval = 2.4
    /// The icon is small and turns slowly; more frames would only keep the window server busy.
    private static let frameRate: Float = 30
    private static let image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: nil)?
        .withSymbolConfiguration(
            NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.systemYellow]))
        )

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(symbol)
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
        guard let image = Self.image else { return }
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        symbol.contentsScale = scale
        symbol.contents = image.layerContents(forContentsScale: scale)
        symbol.bounds = CGRect(origin: .zero, size: image.size)
        symbol.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
        updateSpin()
    }

    /// Leaves a turning icon alone, so a layout pass doesn't make it jump back.
    private func updateSpin() {
        guard isSpinning else { return symbol.removeAnimation(forKey: Self.key) }
        guard symbol.animation(forKey: Self.key) == nil else { return }
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = 0
        // Clockwise, the way the arrows point.
        animation.toValue = -2 * Double.pi
        animation.duration = Self.secondsPerTurn
        animation.repeatCount = .infinity
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: Self.frameRate / 2, maximum: Self.frameRate, preferred: Self.frameRate)
        symbol.add(animation, forKey: Self.key)
    }
}
