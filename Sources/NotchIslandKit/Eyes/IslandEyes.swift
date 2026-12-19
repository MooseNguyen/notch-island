import SwiftUI

/// A tiny face, `( ●_● )`, in the band under the notch.
///
/// The eyes follow the pointer and blink (sometimes twice). While the pointer rests they
/// glance around; the face smiles `^‿^` (pink, blushing) for a moment when the notch opens,
/// answers what is done in it (see `FaceReaction`), and dozes `–_–` after a minute without
/// pointer movement while the notch is closed. Live activities change the expression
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

    @State private var blinks = 0
    @State private var glance: CGSize = .zero
    @State private var idleSeconds: TimeInterval = 0

    private static let gap = EyeGaze.gap
    /// How far the mouth's middle sits below the eyes' middle.
    private static let mouthDrop: CGFloat = 5.5
    /// Around each eye, for its wider shapes and the glow.
    private static let eyeRoom: CGFloat = 18
    private static let morph = Animation.spring(response: 0.38, dampingFraction: 0.78)

    /// Each mood has its own colour, and a capture that of its kind; the change animates with the expression.
    private var tint: Color {
        if case .capture(let kind) = activity { return kind.tint }
        switch mood {
        case .neutral, .squinting: return .white
        case .happy, .grooving: return Color(red: 1.0, green: 0.55, blue: 0.75)
        case .surprised, .wink: return Color(red: 0.35, green: 0.85, blue: 1.0)
        case .sleepy: return Color(red: 0.65, green: 0.6, blue: 1.0)
        case .celebrating: return Color(red: 1.0, green: 0.82, blue: 0.3)
        case .determined, .alert: return Color(red: 1.0, green: 0.6, blue: 0.25)
        case .tired: return Color(red: 1.0, green: 0.35, blue: 0.35)
        case .upset: return Color(red: 1.0, green: 0.2, blue: 0.25)
        case .charged: return Color(red: 0.4, green: 0.95, blue: 0.5)
        case .waiting, .eating: return Color(red: 1.0, green: 0.9, blue: 0.45)
        case .refusing: return Color(red: 1.0, green: 0.6, blue: 0.5)
        }
    }

    private var mood: FaceMood {
        FaceMood.resolve(isOpen: model.isOpen, activity: activity, idleSeconds: idleSeconds, reaction: model.reaction)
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
        HStack(spacing: 4) {
            Bracket(opensLeft: true, tint: tint)
                .modifier(MoodGlow(mood: mood, tint: tint))
            HStack(spacing: Self.gap) {
                eye(side: -1)
                eye(side: 1)
            }
            .background {
                if mood == .happy || mood == .celebrating {
                    HStack(spacing: Self.gap + 2) {
                        Cheek()
                        Cheek()
                    }
                    .offset(y: 3)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay {
                mood.mouth
                    .fill(tint.opacity(mood == .sleepy ? 0.6 : 0.95))
                    .modifier(MoodGlow(mood: mood, tint: tint))
                    .frame(width: 8, height: 4)
                    .opacity(showsMouth ? 1 : 0)
                    .scaleEffect(showsMouth ? 1 : 0.3)
                    .offset(y: Self.mouthDrop)
            }
            Bracket(opensLeft: false, tint: tint)
                .modifier(MoodGlow(mood: mood, tint: tint))
        }
        .offset(y: -EyeGaze.lift)
        // Room for the glow and the nod, so the hosting view doesn't clip them.
        .padding(6)
        .animation(Self.morph, value: mood)
        .animation(Self.morph, value: showsMouth)
    }

    private func eye(side: CGFloat) -> some View {
        GazeHost(model: model, side: side, fixedLook: fixedLook, blinks: blinks, content: Eye(mood: mood, tint: tint, side: side)
            .modifier(MoodGlow(mood: mood, tint: tint))
            .frame(width: Self.eyeRoom, height: Self.eyeRoom)
            // Its own hosting view, so the change of mood is animated here too.
            .animation(Self.morph, value: mood))
            .frame(width: Self.eyeRoom, height: Self.eyeRoom)
            .padding(.horizontal, (EyeGaze.eyeSize.width - Self.eyeRoom) / 2)
            .padding(.vertical, (EyeGaze.eyeSize.height - Self.eyeRoom) / 2)
    }

    /// The open notch's plain and smiling faces are just eyes; a reaction brings the mouth back.
    private var showsMouth: Bool {
        !(model.isOpen && (mood == .neutral || mood == .happy))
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
                    : CGSize(width: CGFloat.random(in: -2...2), height: CGFloat.random(in: -1...1))
            }
        }
    }

    private func blink() async {
        blinks += 1
        try? await Task.sleep(for: .milliseconds(300))
    }

    /// Where both eyes look when they don't follow the pointer.
    private var fixedLook: CGSize? {
        if case .looking(let side) = model.reaction, mood == .neutral { return CGSize(width: 2.25 * side, height: 0.75) }
        // Waiting on a paused timer: a steady look to the side.
        if mood == .waiting { return CGSize(width: 2, height: -0.75) }
        return idleSeconds < 3 ? nil : glance
    }
}

/// A soft glow in the mood's colour, off while neutral.
private struct MoodGlow: ViewModifier {
    let mood: FaceMood
    let tint: Color

    func body(content: Content) -> some View {
        content.shadow(color: mood == .neutral ? .clear : tint.opacity(0.8), radius: 3)
    }
}

private struct Eye: View {
    let mood: FaceMood
    let tint: Color
    /// -1 for the left eye, 1 for the right one.
    let side: CGFloat

    var body: some View {
        mood.eye(side: side)
            .fill(tint)
            .rotationEffect(.degrees(mood.eyeTilt(side: side)))
            .frame(width: EyeGaze.eyeSize.width, height: EyeGaze.eyeSize.height)
    }
}

/// One side of the face: a thin arc like "(" or ")", as tall as the eyes.
private struct Bracket: View {
    private static let height: CGFloat = 7
    let opensLeft: Bool
    let tint: Color

    var body: some View {
        Path { path in
            let x: CGFloat = opensLeft ? 2 : 0
            path.move(to: CGPoint(x: x, y: 0))
            path.addQuadCurve(to: CGPoint(x: x, y: Self.height), control: CGPoint(x: opensLeft ? -1.2 : 3.2, y: Self.height / 2))
        }
        .stroke(tint.opacity(0.8), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        .frame(width: 2, height: Self.height)
    }
}

/// Pink blush shown under the eyes while happy.
private struct Cheek: View {
    var body: some View {
        Ellipse()
            .fill(Color(red: 1.0, green: 0.4, blue: 0.55).opacity(0.55))
            .frame(width: 3.8, height: 2.2)
    }
}
