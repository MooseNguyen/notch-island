import SwiftUI

/// A check mark that draws itself: the ring closes, then the tick follows. It draws once when it
/// appears and again whenever `trigger` changes, and is still in between.
struct DrawnCheck<Trigger: Equatable>: View {
    let trigger: Trigger
    var size: CGFloat = 14
    var tint: Color = .green
    /// A disc behind the ring, for a check on top of a picture.
    var fill: Color = .clear
    @State private var plays = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                CheckMark(drawn: Drawn(ring: 1, tick: 1), size: size, tint: tint, fill: fill)
            } else {
                Color.clear
                    .keyframeAnimator(initialValue: Drawn(), trigger: plays) { view, drawn in
                        view.overlay { CheckMark(drawn: drawn, size: size, tint: tint, fill: fill) }
                    } keyframes: { _ in
                        KeyframeTrack(\.ring) {
                            MoveKeyframe(0)
                            CubicKeyframe(1, duration: 0.4)
                        }
                        KeyframeTrack(\.tick) {
                            MoveKeyframe(0)
                            LinearKeyframe(0, duration: 0.3)
                            SpringKeyframe(1, duration: 0.35, spring: .snappy)
                        }
                    }
            }
        }
        .frame(width: size, height: size)
        .onAppear { plays += 1 }
        .onChange(of: trigger) { plays += 1 }
        .accessibilityElement()
        .accessibilityLabel("Done")
    }
}

/// How much of each part is there, 0 to 1.
private struct Drawn {
    var ring: CGFloat = 0
    var tick: CGFloat = 0
}

private struct CheckMark: View {
    let drawn: Drawn
    let size: CGFloat
    let tint: Color
    let fill: Color

    var body: some View {
        let line = StrokeStyle(lineWidth: size * 0.12, lineCap: .round, lineJoin: .round)
        ZStack {
            Circle().fill(fill)
            Circle()
                .inset(by: line.lineWidth / 2)
                .trim(from: 0, to: drawn.ring)
                .stroke(tint, style: line)
                // From the top, like a clock.
                .rotationEffect(.degrees(-90))
            Tick()
                .trim(from: 0, to: drawn.tick)
                .stroke(tint, style: line)
        }
    }
}

private struct Tick: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.29, y: rect.minY + rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.67))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.71, y: rect.minY + rect.height * 0.36))
        return path
    }
}
