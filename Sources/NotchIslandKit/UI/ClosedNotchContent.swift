import SwiftUI

/// The closed notch: a live activity in the wings, the eyes in a band below (with running and
/// finished CI builds and Claude sessions beside them), or the volume or brightness strip while it shows.
struct ClosedNotchContent: View {
    let model: NotchViewModel
    @ObservedObject private var activities: LiveActivityCenter
    private let hud: HUDService
    private let agents: AgentService
    @ObservedObject private var nowPlaying: NowPlayingService
    @ObservedObject private var airDrop: AirDropSender

    init(model: NotchViewModel, environment: AppEnvironment) {
        self.model = model
        _activities = ObservedObject(wrappedValue: environment.activities)
        hud = environment.hud
        agents = environment.agents
        _nowPlaying = ObservedObject(wrappedValue: environment.nowPlaying)
        _airDrop = ObservedObject(wrappedValue: environment.airDrop)
    }

    private var wingActivity: LiveActivity? {
        ClosedLayout.wingActivity(activities.current, eyesEnabled: model.eyesEnabled)
    }

    private var wingWidth: CGFloat {
        ClosedLayout.wingWidth(activity: wingActivity)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let activity = wingActivity {
                    ActivityWings(activity: activity, captureID: activities.lastCapture?.id, notchWidth: model.notchSize.width, wingWidth: wingWidth, artwork: ActivityArtwork.image(for: activity, nowPlaying: nowPlaying.artwork, sent: airDrop.sent?.preview))
                } else {
                    Color.clear
                }
            }
            .transition(.opacity)
            .frame(height: model.notchSize.height)

            ZStack {
                if model.eyesEnabled {
                    IslandEyes(model: model, activity: activities.current)
                        .overlay { RunningBand(builds: activities.runningBuilds, finished: activities.finished, agents: agents) }
                        .opacity(model.hudVisible ? 0 : 1)
                }
                HUDBand(hud: hud, width: model.notchSize.width + 2 * wingWidth)
            }
        }
        .onAppear { model.closedWingWidth = wingWidth }
        .onChange(of: wingWidth) { _, width in model.closedWingWidth = width }
    }
}
