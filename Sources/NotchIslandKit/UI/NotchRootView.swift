import SwiftUI

/// Root of the panel: draws the notch shape and switches between closed and open content.
struct NotchRootView: View {
    let model: NotchViewModel
    let environment: AppEnvironment
    let onSettings: () -> Void
    @ObservedObject private var settings: AppSettings

    init(model: NotchViewModel, environment: AppEnvironment, onSettings: @escaping () -> Void) {
        self.model = model
        self.environment = environment
        self.onSettings = onSettings
        _settings = ObservedObject(wrappedValue: environment.settings)
    }

    private var ear: CGFloat { NotchWindowController.earRadius }
    private var bottomRadius: CGFloat { model.isOpen ? 28 : 12 }

    /// One curve for the shape and its content, so they move together.
    private static let openClose = Animation.spring(response: 0.32, dampingFraction: 0.86)

    var body: some View {
        ZStack(alignment: .top) {
            // Behind the black shape, so the light only shines outward and never on the face.
            CaptureLight(
                activities: environment.activities,
                rim: NotchShape(earRadius: ear, bottomRadius: bottomRadius, closed: false)
            )

            NotchShape(earRadius: ear, bottomRadius: bottomRadius)
                .fill(Color.black)
                .shadow(color: .black.opacity(model.isOpen ? 0.45 : 0), radius: 12, y: 4)

            // Over the open dashboard it would be a glare.
            if !model.isOpen {
                CaptureFlash(activities: environment.activities, shape: NotchShape(earRadius: ear, bottomRadius: bottomRadius))
            }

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
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.hudVisible)
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: model.closedWingWidth)
        .preferredColorScheme(.dark)
    }
}
