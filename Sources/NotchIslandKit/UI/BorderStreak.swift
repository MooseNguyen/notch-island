import SwiftUI

/// A glowing head that draws the notch rim, from the left ear, around the bottom, up to the
/// right ear, and leaves a lit border behind it. `phase` is how much of the rim is drawn (0...1);
/// SwiftUI animates it. Going back to 0 retracts the border.
struct BorderStreak: View, Animatable {
    var phase: Double
    let earRadius: CGFloat
    let bottomRadius: CGFloat

    /// Length of the glowing head as a fraction of the rim.
    private static let headLength = 0.06

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    var body: some View {
        let drawn = min(max(phase, 0), 1)
        let rim = NotchShape(earRadius: earRadius, bottomRadius: bottomRadius, closed: false)
        let body = NotchShape(earRadius: earRadius, bottomRadius: bottomRadius)
        let colors = LinearGradient(colors: [Theme.accent, .cyan, Theme.accent], startPoint: .leading, endPoint: .trailing)
        // The head shows while the rim is being drawn and fades as it reaches the end.
        let headOpacity = drawn > 0 ? min(1, (1 - drawn) * 10) : 0
        ZStack {
            // The border left behind.
            rim.trim(from: 0, to: drawn)
                .stroke(colors, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .shadow(color: .cyan.opacity(0.6), radius: 3)
            // The head: a short, bright glow that bleeds a little into the notch body.
            Group {
                rim.trim(from: max(0, drawn - Self.headLength), to: drawn)
                    .stroke(Color.cyan, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .blur(radius: 6)
                    .clipShape(body)
                rim.trim(from: max(0, drawn - Self.headLength / 2), to: drawn)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .shadow(color: .cyan, radius: 4)
            }
            .opacity(headOpacity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
