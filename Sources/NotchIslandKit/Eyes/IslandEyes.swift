import SwiftUI

/// A tiny face, `( ●_● )`, in the band under the notch.
///
/// The eyes follow the pointer and blink (sometimes twice). While the pointer rests they
/// glance around; the face smiles `^‿^` (pink, blushing) when the notch is open, looks surprised `●o●` on a
/// copy or screenshot, and dozes `–_–` after a minute without pointer movement.
/// One slow task drives blinks, glances and the sleep check; nothing redraws on a timer otherwise.
struct IslandEyes: View {
    let model: NotchViewModel
    /// A copy or screenshot activity is showing.
    var capturing = false

    @State private var blinking = false
    @State private var glance: CGSize = .zero
    @State private var idleSeconds: TimeInterval = 0
    @State private var breathing = false

    private static let eyeSize = CGSize(width: 4, height: 5)
    private static let gap: CGFloat = 9
    private static let pupilTravel: CGFloat = 2.5
    private static let spring = Animation.spring(response: 0.3, dampingFraction: 0.6)

    /// Each mood has its own colour; the change animates with the expression.
    private var tint: Color {
        switch mood {
        case .neutral: return .white
        case .happy: return Color(red: 1.0, green: 0.55, blue: 0.75)
        case .surprised: return Color(red: 0.35, green: 0.85, blue: 1.0)
        case .sleepy: return Color(red: 0.65, green: 0.6, blue: 1.0)
        }
    }

    private var mood: FaceMood {
        FaceMood.resolve(isOpen: model.isOpen, capturing: capturing, idleSeconds: idleSeconds)
    }

    var body: some View {
        HStack(spacing: 5) {
            Bracket(opensLeft: true, tint: tint)
            HStack(spacing: Self.gap) {
                Eye(size: Self.eyeSize, mood: mood, tint: tint, blinking: blinking)
                    .offset(offset(for: -1))
                Eye(size: Self.eyeSize, mood: mood, tint: tint, blinking: blinking)
                    .offset(offset(for: 1))
            }
            .background {
                if mood == .happy {
                    HStack(spacing: Self.gap + Self.eyeSize.width + 2) {
                        Cheek()
                        Cheek()
                    }
                    .offset(y: 4)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottom) { Mouth(mood: mood, tint: tint).offset(y: 6) }
            Bracket(opensLeft: false, tint: tint)
        }
        // A slow rise and fall while asleep.
        .offset(y: mood == .sleepy && breathing ? 1 : 0)
        .scaleEffect(mood == .surprised ? 1.15 : 1)
        // A soft glow in the mood's colour, off while neutral.
        .shadow(color: mood == .neutral ? .clear : tint.opacity(0.8), radius: 3)
        .animation(Self.spring, value: mood)
        .animation(mood == .sleepy ? .easeInOut(duration: 1.6).repeatForever(autoreverses: true) : .default, value: breathing)
        .frame(maxWidth: .infinity)
        .frame(height: NotchMetrics.eyeBandHeight)
        .accessibilityHidden(true)
        .onChange(of: mood) { _, mood in breathing = mood == .sleepy }
        .onChange(of: model.pointer) { _, _ in
            idleSeconds = 0
            if glance != .zero { withAnimation(Self.spring) { glance = .zero } }
        }
        .task { await life() }
    }

    /// Blinks every few seconds; while the pointer rests, also glances around and counts idle time.
    private func life() async {
        var lastWake = ContinuousClock.now
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 2.5...5)))
            let now = ContinuousClock.now
            let elapsed = now - lastWake
            lastWake = now
            idleSeconds += Double(elapsed.components.seconds)

            if mood != .sleepy {
                await blink()
                if Int.random(in: 0..<4) == 0 { await blink() }
            }
            if mood == .neutral, idleSeconds >= 3 {
                withAnimation(Self.spring) {
                    glance = Bool.random()
                        ? .zero
                        : CGSize(width: CGFloat.random(in: -2.5...2.5), height: CGFloat.random(in: -1.5...1.5))
                }
            }
        }
    }

    private func blink() async {
        blinking = true
        try? await Task.sleep(for: .milliseconds(120))
        blinking = false
        try? await Task.sleep(for: .milliseconds(140))
    }

    /// `side` is -1 for the left eye and 1 for the right one.
    private func offset(for side: CGFloat) -> CGSize {
        guard idleSeconds < 3 else { return glance }
        let screen = model.screenFrame
        // The band sits directly under the notch, centred on the screen, whether open or closed.
        let eye = CGPoint(
            x: screen.midX + side * (Self.eyeSize.width + Self.gap) / 2,
            y: screen.maxY - model.notchSize.height - NotchMetrics.eyeBandHeight / 2
        )
        let vector = EyeMath.pupilOffset(eye: eye, pointer: model.pointer, maxRadius: Self.pupilTravel)
        // Screen coordinates grow upward; SwiftUI's grow downward.
        return CGSize(width: vector.dx, height: -vector.dy)
    }
}

private struct Eye: View {
    let size: CGSize
    let mood: FaceMood
    let tint: Color
    let blinking: Bool

    var body: some View {
        Group {
            switch mood {
            case .happy:
                // "^" shape.
                Path { path in
                    path.move(to: CGPoint(x: 0, y: size.height * 0.7))
                    path.addQuadCurve(to: CGPoint(x: size.width, y: size.height * 0.7), control: CGPoint(x: size.width / 2, y: -1))
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            case .sleepy:
                Capsule().fill(tint.opacity(0.85)).frame(height: 1.5)
            case .neutral, .surprised:
                Ellipse().fill(tint)
                    .scaleEffect(mood == .surprised ? 1.2 : 1)
            }
        }
        .frame(width: size.width, height: size.height)
        .scaleEffect(x: 1, y: blinking ? 0.12 : 1)
        .animation(.easeInOut(duration: 0.07), value: blinking)
    }
}

/// "_" by default, a smile when happy, an "o" when surprised.
private struct Mouth: View {
    let mood: FaceMood
    let tint: Color

    var body: some View {
        Group {
            switch mood {
            case .surprised:
                Circle().stroke(tint, lineWidth: 1.5).frame(width: 4, height: 4)
            case .happy:
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 0))
                    path.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 3.5, y: 4))
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 7, height: 3)
            case .neutral, .sleepy:
                Capsule().fill(tint.opacity(mood == .sleepy ? 0.6 : 0.9))
                    .frame(width: mood == .sleepy ? 4 : 7, height: 1.8)
            }
        }
        .frame(width: 8, height: 4)
    }
}

/// One side of the face: a thin arc like "(" or ")".
private struct Bracket: View {
    let opensLeft: Bool
    let tint: Color

    var body: some View {
        Path { path in
            let x: CGFloat = opensLeft ? 4 : 0
            path.move(to: CGPoint(x: x, y: 0))
            path.addQuadCurve(to: CGPoint(x: x, y: 14), control: CGPoint(x: opensLeft ? -2 : 6, y: 7))
        }
        .stroke(tint.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        .frame(width: 4, height: 14)
    }
}

/// Pink blush shown under the eyes while happy.
private struct Cheek: View {
    var body: some View {
        Ellipse()
            .fill(Color(red: 1.0, green: 0.4, blue: 0.55).opacity(0.55))
            .frame(width: 5, height: 3)
    }
}
