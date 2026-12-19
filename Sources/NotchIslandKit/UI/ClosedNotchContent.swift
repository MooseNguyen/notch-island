import SwiftUI

/// The closed notch: the HUD or a live activity in the wings, and the eyes in a band below
/// (with a running CI build beside them).
struct ClosedNotchContent: View {
    let model: NotchViewModel
    @ObservedObject private var activities: LiveActivityCenter
    @ObservedObject private var hud: HUDService
    @ObservedObject private var nowPlaying: NowPlayingService
    @ObservedObject private var airDrop: AirDropSender

    init(model: NotchViewModel, environment: AppEnvironment) {
        self.model = model
        _activities = ObservedObject(wrappedValue: environment.activities)
        _hud = ObservedObject(wrappedValue: environment.hud)
        _nowPlaying = ObservedObject(wrappedValue: environment.nowPlaying)
        _airDrop = ObservedObject(wrappedValue: environment.airDrop)
    }

    private var wingActivity: LiveActivity? {
        ClosedLayout.wingActivity(activities.current, eyesEnabled: model.eyesEnabled)
    }

    private var wingWidth: CGFloat {
        ClosedLayout.wingWidth(activity: wingActivity, hudVisible: hud.visible != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let kind = hud.visible {
                    HUDWings(kind: kind, notchWidth: model.notchSize.width, wingWidth: wingWidth)
                } else if let activity = wingActivity {
                    ActivityWings(activity: activity, notchWidth: model.notchSize.width, wingWidth: wingWidth, artwork: ActivityArtwork.image(for: activity, nowPlaying: nowPlaying.artwork, sent: airDrop.sent?.preview))
                } else {
                    Color.clear
                }
            }
            .transition(.opacity)
            .frame(height: model.notchSize.height)

            if model.eyesEnabled {
                IslandEyes(model: model, activity: activities.current)
                    .overlay {
                        if case .ciRunning(let count, let minutesLeft) = activities.current {
                            CIRunningBand(count: count, minutesLeft: minutesLeft)
                                .transition(.opacity)
                        }
                    }
            }
        }
        .onAppear { model.closedWingWidth = wingWidth }
        .onChange(of: wingWidth) { _, width in model.closedWingWidth = width }
    }
}
