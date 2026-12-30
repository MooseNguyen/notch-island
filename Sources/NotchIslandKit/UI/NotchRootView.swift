import SwiftUI

/// Root of the panel: draws the notch shape and switches between closed and open content.
struct NotchRootView: View {
    let model: NotchViewModel
    let environment: AppEnvironment
    let onSettings: () -> Void
    private let settings: AppSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: NotchViewModel, environment: AppEnvironment, onSettings: @escaping () -> Void) {
        self.model = model
        self.environment = environment
        self.onSettings = onSettings
        settings = environment.settings
    }

    private var ear: CGFloat { model.earRadius }
    private var bottomRadius: CGFloat { model.isOpen ? 28 : 12 }

    /// Has to fit in the panel's room below the tallest tab.
    private static let bulgeDepth: CGFloat = 16

    /// One curve for the shape and its content, so they move together.
    private static let openClose = Animation.spring(response: 0.32, dampingFraction: 0.86)
    /// Slower than `openClose`: the drop still hangs when the notch has arrived, or it would
    /// be lost in the movement.
    private static let bulgeSettle = Animation.spring(response: 0.6, dampingFraction: 1)

    var body: some View {
        ZStack(alignment: .top) {
            SteppedValue(value: model.isOpen ? 1 : 0) { openness in
                silhouette(bulge: NotchBulgeCurve.bulge(openness: openness, depth: reduceMotion ? 0 : Self.bulgeDepth))
                    .animation(Self.openClose, value: model.isOpen)
            }
            .animation(Self.bulgeSettle, value: model.isOpen)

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
        .frame(width: model.shapeSize.width, height: model.shapeSize.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Self.openClose, value: model.isOpen)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: model.selectedTab)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: model.jsonExpanded)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.eyesEnabled)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.hudVisible)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.closedWingWidth)
        .preferredColorScheme(.dark)
    }

    /// The black notch and the light effects on its edge, all with the same outline.
    private func silhouette(bulge: CGFloat) -> some View {
        let shape = NotchShape(earRadius: ear, bottomRadius: bottomRadius, bulge: bulge)
        var rim = shape
        rim.closed = false
        return ZStack {
            // Behind the black shape, so the light only shines outward and never on the face.
            EdgeLight(activities: environment.activities, rim: rim)

            shape
                .fill(Color.black)
                .shadow(color: .black.opacity(model.isOpen ? 0.45 : 0), radius: 12, y: 4)

            // Over the open dashboard it would be a glare.
            if !model.isOpen {
                CaptureFlash(activities: environment.activities, shape: shape)
            }
        }
    }
}
