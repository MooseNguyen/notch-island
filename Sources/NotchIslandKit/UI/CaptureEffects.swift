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

/// Each capture runs a light around the edge of the notch; a screenshot flashes it first, like a
/// camera, while it is closed. Nothing is drawn or animated in between.
struct CaptureLight: View {
    @ObservedObject var activities: LiveActivityCenter
    let rim: NotchShape
    let allowsFlash: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Light {
        var traced: CGFloat = 1
        var glow: Double = 0
        var flash: Double = 0
    }

    var body: some View {
        let kind = activities.lastCapture?.kind ?? .text
        let traces = !reduceMotion
        let flashes = allowsFlash && !reduceMotion && kind == .screenshot
        Color.clear
            .keyframeAnimator(initialValue: Light(), trigger: activities.lastCapture?.id) { view, light in
                view.overlay {
                    ZStack {
                        rim.fill(Color.white.opacity(light.flash))
                        rim.trim(from: 0, to: light.traced)
                            .stroke(kind.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .shadow(color: kind.tint, radius: 5)
                            .opacity(light.glow)
                    }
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
                KeyframeTrack(\.flash) {
                    MoveKeyframe(flashes ? 0.7 : 0)
                    LinearKeyframe(0, duration: 0.3)
                }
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
