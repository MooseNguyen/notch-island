import SwiftUI

/// Root of the panel: draws the notch shape and switches between closed and open content.
struct NotchRootView: View {
    let model: NotchViewModel
    let environment: AppEnvironment
    let onSettings: () -> Void
    @ObservedObject private var settings: AppSettings
    /// How much of the lit border is drawn: 1 while open, 0 while closed.
    @State private var streakPhase = 0.0

    init(model: NotchViewModel, environment: AppEnvironment, onSettings: @escaping () -> Void) {
        self.model = model
        self.environment = environment
        self.onSettings = onSettings
        _settings = ObservedObject(wrappedValue: environment.settings)
    }

    private var ear: CGFloat { NotchWindowController.earRadius }
    private var bottomRadius: CGFloat { model.isOpen ? 28 : 12 }

    /// One curve for the shape, its content and the rim highlight, so they move together.
    private static let openClose = Animation.spring(response: 0.42, dampingFraction: 0.86)
    /// How long drawing the lit border takes. Opening is slow, so the light reads as the notch
    /// unfolding; closing retracts it quickly, in step with the shape.
    private static let openStreakDuration = 1.1
    private static let closeStreakDuration = 0.3

    var body: some View {
        ZStack(alignment: .top) {
            NotchShape(earRadius: ear, bottomRadius: bottomRadius)
                .fill(Color.black)
                .shadow(color: .black.opacity(model.isOpen ? 0.45 : 0), radius: 12, y: 4)

            BorderStreak(phase: streakPhase, earRadius: ear, bottomRadius: bottomRadius)

            if model.isOpen {
                OpenNotchContent(model: model, environment: environment, onSettings: onSettings)
                    .padding(.horizontal, ear)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            } else {
                ClosedNotchContent(model: model, environment: environment)
                    .padding(.horizontal, ear)
                    .transition(.opacity)
            }
        }
        .frame(width: model.shapeSize(earRadius: ear).width, height: model.shapeSize(earRadius: ear).height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Self.openClose, value: model.isOpen)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: model.selectedTab)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: model.jsonExpanded)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.eyesEnabled)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.closedWingWidth)
        .preferredColorScheme(.dark)
        .onChange(of: model.isOpen) { _, isOpen in
            // Opening draws the lit border around the rim; closing retracts it with the shape.
            if isOpen {
                withAnimation(.timingCurve(0.4, 0, 0.3, 1, duration: Self.openStreakDuration)) { streakPhase = 1 }
            } else {
                withAnimation(.easeIn(duration: Self.closeStreakDuration)) { streakPhase = 0 }
            }
        }
    }
}
