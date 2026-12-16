import Foundation

/// The expression of the little face under the notch.
enum FaceMood: Equatable {
    case neutral, happy, surprised, sleepy
    /// Reactions to events.
    case wink, celebrating, determined, tired, charged, alert
    /// Moods that last while something is going on.
    case grooving, waiting

    /// Without pointer movement for this long, the closed face dozes off.
    static let sleepAfter: TimeInterval = 60
    /// A meeting this close makes the face look up.
    static let meetingAlertSeconds: TimeInterval = 120

    /// An event beats everything; an open notch is happy; music and a paused timer show only
    /// on the closed notch; with nothing going on the face dozes off after a minute.
    static func resolve(isOpen: Bool, activity: LiveActivity?, idleSeconds: TimeInterval) -> FaceMood {
        if let activity, let reaction = reaction(to: activity) { return reaction }
        if isOpen { return .happy }
        if let activity, let ambient = ambient(for: activity) { return ambient }
        return idleSeconds >= sleepAfter ? .sleepy : .neutral
    }

    /// Bounces, nods or breathes on a loop.
    var moves: Bool {
        switch self {
        case .celebrating, .grooving, .sleepy: return true
        default: return false
        }
    }

    private static func reaction(to activity: LiveActivity) -> FaceMood? {
        switch activity {
        case .capture: return .surprised
        case .shared, .downloaded: return .wink
        case .timerAlert(.focusEnded): return .celebrating
        case .timerAlert(.breakEnded): return .determined
        case .batteryAlert(.macFull): return .charged
        case .batteryAlert: return .tired
        case .update: return .happy
        case .microphone(.cannotMute): return .surprised
        case .microphone(.muted), .inUse: return nil
        case .power(let charging, _): return charging ? .charged : nil
        case .meeting(_, let startsIn): return startsIn <= meetingAlertSeconds ? .alert : nil
        case .pomodoro, .download, .nowPlaying: return nil
        }
    }

    private static func ambient(for activity: LiveActivity) -> FaceMood? {
        switch activity {
        case .pomodoro(_, _, let paused): return paused ? .waiting : nil
        case .nowPlaying(let isPlaying): return isPlaying ? .grooving : nil
        default: return nil
        }
    }
}
