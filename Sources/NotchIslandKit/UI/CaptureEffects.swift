import SwiftUI

extension CaptureKind {
    /// Green for anything copied, blue for a screenshot: the wings, the face and the light
    /// around the notch share it.
    var tint: Color {
        switch self {
        case .screenshot: return Color(red: 0.35, green: 0.85, blue: 1.0)
        case .text, .image, .plainText: return Color(red: 0.3, green: 0.9, blue: 0.45)
        }
    }
}

extension LiveActivityCenter.EdgeLight.Cause {
    var tint: Color {
        switch self {
        case .capture(let kind): return kind.tint
        case .success: return CaptureKind.text.tint
        }
    }
}

/// Each capture, and each build or session that finishes, runs a light around the edge of the notch. Nothing is drawn or animated in between.
struct EdgeLight: View {
    @ObservedObject var activities: LiveActivityCenter
    let rim: NotchShape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Light {
        var traced: CGFloat = 1
        var glow: Double = 0
    }

    var body: some View {
        let tint = (activities.edgeLight?.cause ?? .success).tint
        let traces = !reduceMotion
        // Half of the line hides behind the notch.
        let line = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)
        Color.clear
            .keyframeAnimator(initialValue: Light(), trigger: activities.edgeLight?.id) { view, light in
                view.overlay {
                    rim.trim(from: 0, to: light.traced)
                        .stroke(tint, style: line)
                        .shadow(color: tint, radius: 5)
                        .opacity(light.glow)
                }
            } keyframes: { _ in
                KeyframeTrack(\.traced) {
                    MoveKeyframe(traces ? 0 : 1)
                    CubicKeyframe(1, duration: 0.55)
                }
                KeyframeTrack(\.glow) {
                    LinearKeyframe(1, duration: 0.1)
                    LinearKeyframe(1, duration: 0.6)
                    LinearKeyframe(0, duration: 0.4)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A screenshot flashes the closed notch, like a camera.
struct CaptureFlash: View {
    @ObservedObject var activities: LiveActivityCenter
    let shape: NotchShape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let flashes = !reduceMotion && activities.lastCapture?.kind == .screenshot
        Color.clear
            .keyframeAnimator(initialValue: 0.0, trigger: activities.lastCapture?.id) { view, flash in
                view.overlay { shape.fill(Color.white.opacity(flash)) }
            } keyframes: { _ in
                MoveKeyframe(flashes ? 0.7 : 0)
                LinearKeyframe(0, duration: 0.3)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Springs a symbol in as it appears. Symbol effects only play on a later change, so they
/// never show on a symbol that has just been added.
struct PopIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isShown || reduceMotion ? 1 : 0.2)
            .rotationEffect(.degrees(isShown || reduceMotion ? 0 : -25))
            .onAppear {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { isShown = true }
            }
    }
}
