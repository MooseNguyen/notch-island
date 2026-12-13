import SwiftUI

/// The closed notch: the HUD or a live activity in the wings, and the eyes in a band below.
struct ClosedNotchContent: View {
    let model: NotchViewModel
    @ObservedObject private var activities: LiveActivityCenter
    @ObservedObject private var hud: HUDService

    init(model: NotchViewModel, environment: AppEnvironment) {
        self.model = model
        _activities = ObservedObject(wrappedValue: environment.activities)
        _hud = ObservedObject(wrappedValue: environment.hud)
    }

    private var wingWidth: CGFloat {
        ClosedLayout.wingWidth(activity: activities.current, hudVisible: hud.visible != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let kind = hud.visible {
                    HUDWings(kind: kind, notchWidth: model.notchSize.width, wingWidth: wingWidth)
                } else if let activity = activities.current {
                    ActivityWings(activity: activity, notchWidth: model.notchSize.width, wingWidth: wingWidth)
                } else {
                    Color.clear
                }
            }
            .transition(.opacity)
            .frame(height: model.notchSize.height)

            if model.eyesEnabled {
                IslandEyes(model: model, capturing: activities.current?.isCapture ?? false)
            }
        }
        .onAppear { model.closedWingWidth = wingWidth }
        .onChange(of: wingWidth) { _, width in model.closedWingWidth = width }
    }
}
