import SwiftUI

/// A tiny face, `( ●_● )`, in the band under the notch.
///
/// The eyes follow the pointer and blink (sometimes twice). While the pointer rests they
/// glance around; the face smiles `^‿^` (pink, blushing) when the notch is open and dozes
/// `–_–` after a minute without pointer movement. Live activities change the expression
/// (see `FaceMood.resolve`): surprised on a capture, a wink when files are sent or a download
/// finishes, a bounce when focus ends, a squint when the break ends, droopy when a battery is
/// low, green when charging, wide eyes before a meeting, a nod while music plays, and a
/// sideways look while the timer is paused.
/// One slow task drives blinks, glances and the sleep check; nothing redraws on a timer otherwise.
struct IslandEyes: View {
    let model: NotchViewModel
    /// The live activity on the notch, if any.
    var activity: LiveActivity?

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
        case .happy, .grooving: return Color(red: 1.0, green: 0.55, blue: 0.75)
        case .surprised, .wink: return Color(red: 0.35, green: 0.85, blue: 1.0)
        case .sleepy: return Color(red: 0.65, green: 0.6, blue: 1.0)
        case .celebrating: return Color(red: 1.0, green: 0.82, blue: 0.3)
        case .determined, .alert: return Color(red: 1.0, green: 0.6, blue: 0.25)
        case .tired: return Color(red: 1.0, green: 0.35, blue: 0.35)
        case .charged: return Color(red: 0.4, green: 0.95, blue: 0.5)
        case .waiting: return Color(red: 1.0, green: 0.9, blue: 0.45)
        }
    }

    private var mood: FaceMood {
        FaceMood.resolve(isOpen: model.isOpen, activity: activity, idleSeconds: idleSeconds)
    }

    var body: some View {
        HStack(spacing: 5) {
            Bracket(opensLeft: true, tint: tint)
            HStack(spacing: Self.gap) {
                Eye(size: Self.eyeSize, mood: mood, tint: tint, blinking: blinking, side: -1)
                    .offset(offset(for: -1))
                Eye(size: Self.eyeSize, mood: mood, tint: tint, blinking: blinking, side: 1)
                    .offset(offset(for: 1))
            }
            .background {
                if mood == .happy || mood == .celebrating {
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
        // Looping motion: a slow rise and fall asleep, a hop when celebrating, a nod to music.
        .offset(y: motionOffset)
        .rotationEffect(.degrees(mood == .grooving && breathing ? 6 : mood == .grooving ? -6 : 0))
        .scaleEffect(mood == .surprised || mood == .alert ? 1.15 : 1)
        // A soft glow in the mood's colour, off while neutral.
        .shadow(color: mood == .neutral ? .clear : tint.opacity(0.8), radius: 3)
        .animation(Self.spring, value: mood)
        .animation(motionAnimation, value: breathing)
        .frame(maxWidth: .infinity)
        .frame(height: NotchMetrics.eyeBandHeight)
        .accessibilityHidden(true)
        .onChange(of: mood) { _, mood in
            breathing = false
            // Start the loop on the next frame so it animates from rest.
            if mood.moves { DispatchQueue.main.async { breathing = true } }
        }
        .onChange(of: model.pointer) { _, _ in
            idleSeconds = 0
            if glance != .zero { withAnimation(Self.spring) { glance = .zero } }
        }
        .task { await life() }
    }

    private var motionOffset: CGFloat {
        guard breathing else { return 0 }
        switch mood {
        case .sleepy: return 1
        case .celebrating: return -2.5
        default: return 0
        }
    }

    private var motionAnimation: Animation {
        switch mood {
        case .sleepy: return .easeInOut(duration: 1.6).repeatForever(autoreverses: true)
        case .celebrating: return .easeOut(duration: 0.22).repeatForever(autoreverses: true)
        case .grooving: return .easeInOut(duration: 0.42).repeatForever(autoreverses: true)
        default: return .default
        }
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

            if ![.sleepy, .tired, .wink].contains(mood) {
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
        // Waiting on a paused timer: a steady look to the side.
        if mood == .waiting { return CGSize(width: 2.5, height: -1) }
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
    /// -1 for the left eye, 1 for the right one.
    let side: CGFloat

    var body: some View {
        Group {
            switch mood {
            case .happy, .celebrating, .charged:
                arch
            case .wink where side > 0:
                arch
            case .sleepy:
                Capsule().fill(tint.opacity(0.85)).frame(height: 1.5)
            case .determined:
                // A squint, tilted inward.
                Capsule().fill(tint)
                    .frame(height: 2)
                    .rotationEffect(.degrees(side * -20))
            case .tired:
                // A heavy lid: only the lower half of the eye shows.
                Ellipse().fill(tint)
                    .mask(Rectangle().frame(height: size.height / 2).offset(y: size.height / 4))
            case .neutral, .surprised, .alert, .grooving, .waiting, .wink:
                Ellipse().fill(tint)
                    .scaleEffect(mood == .surprised ? 1.2 : mood == .alert ? 1.35 : 1)
            }
        }
        .frame(width: size.width, height: size.height)
        .scaleEffect(x: 1, y: blinking ? 0.12 : 1)
    }

    /// "^" shape.
    private var arch: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: size.height * 0.7))
            path.addQuadCurve(to: CGPoint(x: size.width, y: size.height * 0.7), control: CGPoint(x: size.width / 2, y: -1))
        }
        .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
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
            case .surprised, .alert:
                Circle().stroke(tint, lineWidth: 1.5).frame(width: 4, height: 4)
            case .celebrating:
                // A wide open grin.
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 0))
                    path.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 3.5, y: 6))
                    path.closeSubpath()
                }
                .fill(tint)
                .frame(width: 7, height: 4)
            case .happy, .wink, .charged, .grooving:
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 0))
                    path.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 3.5, y: 4))
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 7, height: 3)
            case .tired:
                // A small frown.
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 3))
                    path.addQuadCurve(to: CGPoint(x: 6, y: 3), control: CGPoint(x: 3, y: -1))
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 6, height: 3)
            case .neutral, .sleepy, .determined, .waiting:
                Capsule().fill(tint.opacity(mood == .sleepy ? 0.6 : 0.9))
                    .frame(width: mood == .neutral ? 7 : 4, height: 1.8)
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
