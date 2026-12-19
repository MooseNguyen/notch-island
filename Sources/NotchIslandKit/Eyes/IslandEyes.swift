import SwiftUI

/// A tiny face, `( ●_● )`, in the band under the notch.
///
/// The eyes follow the pointer and blink (sometimes twice). While the pointer rests they
/// glance around; the face smiles `^‿^` (pink, blushing) when the notch is open and dozes
/// `–_–` after a minute without pointer movement. Live activities change the expression
/// (see `FaceMood.resolve`): surprised on a capture, a wink when files are sent or a download
/// finishes, a bounce when focus ends, a squint when the break ends, droopy when a battery is
/// low, green when charging, wide eyes before a meeting, a nod while music plays, a
/// sideways look while the timer is paused, and a red head shake when a CI build fails.
/// One slow task drives blinks, glances and the sleep check; nothing redraws on a timer otherwise.
/// The eyes, reacting to the current live activity. Only this small view watches the
/// activities, so a Pomodoro tick (every second) doesn't re-evaluate the whole open notch.
struct ActivityEyes: View {
    let model: NotchViewModel
    @ObservedObject var activities: LiveActivityCenter

    var body: some View {
        IslandEyes(model: model, activity: activities.current)
    }
}

struct IslandEyes: View {
    let model: NotchViewModel
    /// The live activity on the notch, if any.
    var activity: LiveActivity?

    @State private var blinking = false
    @State private var glance: CGSize = .zero
    @State private var idleSeconds: TimeInterval = 0

    private static let eyeSize = EyeGaze.eyeSize
    private static let gap = EyeGaze.gap
    private static let spring = Animation.spring(response: 0.3, dampingFraction: 0.6)

    /// Each mood has its own colour, and a capture that of its kind; the change animates with the expression.
    private var tint: Color {
        if case .capture(let kind) = activity { return kind.tint }
        switch mood {
        case .neutral: return .white
        case .happy, .grooving: return Color(red: 1.0, green: 0.55, blue: 0.75)
        case .surprised, .wink: return Color(red: 0.35, green: 0.85, blue: 1.0)
        case .sleepy: return Color(red: 0.65, green: 0.6, blue: 1.0)
        case .celebrating: return Color(red: 1.0, green: 0.82, blue: 0.3)
        case .determined, .alert: return Color(red: 1.0, green: 0.6, blue: 0.25)
        case .tired: return Color(red: 1.0, green: 0.35, blue: 0.35)
        case .upset: return Color(red: 1.0, green: 0.2, blue: 0.25)
        case .charged: return Color(red: 0.4, green: 0.95, blue: 0.5)
        case .waiting: return Color(red: 1.0, green: 0.9, blue: 0.45)
        }
    }

    private var mood: FaceMood {
        FaceMood.resolve(isOpen: model.isOpen, activity: activity, idleSeconds: idleSeconds)
    }

    var body: some View {
        // Looping motion (asleep, celebrating, music) runs in Core Animation; see EyeLoopHost.
        EyeLoopHost(loop: EyeLoop(mood: mood), content: face)
            .frame(maxWidth: .infinity)
            .frame(height: NotchMetrics.eyeBandHeight)
            .accessibilityHidden(true)
            .onChange(of: model.pointerSecond) { _, _ in
                idleSeconds = 0
                if glance != .zero { glance = .zero }
            }
            .task { await life() }
    }

    /// The face itself. It lives in its own hosting view, so animations are declared here:
    /// transactions from this view don't reach it.
    private var face: some View {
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
        .scaleEffect(mood == .surprised || mood == .alert ? 1.15 : 1)
        // A soft glow in the mood's colour, off while neutral.
        .shadow(color: mood == .neutral ? .clear : tint.opacity(0.8), radius: 3)
        // Room for the glow and the nod, so the hosting view doesn't clip them.
        .padding(4)
        .animation(Self.spring, value: mood)
        .animation(Self.spring, value: glance)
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

            if ![.sleepy, .tired, .wink, .upset].contains(mood) {
                await blink()
                if Int.random(in: 0..<4) == 0 { await blink() }
            }
            if mood == .neutral, idleSeconds >= 3 {
                glance = Bool.random()
                    ? .zero
                    : CGSize(width: CGFloat.random(in: -2.5...2.5), height: CGFloat.random(in: -1.5...1.5))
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
        return side < 0 ? model.gaze.left : model.gaze.right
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
            case .upset:
                // Sad slits, outer corners down: "( ╥_╥ )" without the tears.
                Capsule().fill(tint)
                    .frame(height: 2)
                    .rotationEffect(.degrees(side * 20))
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
            case .tired, .upset:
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
