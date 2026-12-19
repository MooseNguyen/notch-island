import Foundation

/// The expression of the little face under the notch.
enum FaceMood: Equatable {
    case neutral, happy, surprised, sleepy
    /// Reactions to events.
    case wink, celebrating, determined, tired, charged, alert
    /// A CI build just failed.
    case upset
    /// Answers to something done in the open notch; see `FaceReaction`.
    case refusing, eating, squinting
    /// Moods that last while something is going on.
    case grooving, waiting

    /// Without pointer movement for this long, the closed face dozes off.
    static let sleepAfter: TimeInterval = 60
    /// A meeting this close makes the face look up.
    static let meetingAlertSeconds: TimeInterval = 120

    /// A capture beats everything, then the answer to what was just done in the notch, then
    /// other events, then the greeting on opening. Music, a paused timer and sleep show only on
    /// the closed notch: the open one goes back to its plain face.
    static func resolve(isOpen: Bool, activity: LiveActivity?, idleSeconds: TimeInterval, reaction: FaceReaction? = nil) -> FaceMood {
        if case .capture = activity, let activity { return self.reaction(to: activity) ?? .neutral }
        if let reaction, reaction.isAnswer { return reaction.mood }
        if let activity, let mood = self.reaction(to: activity) { return mood }
        if let reaction { return reaction.mood }
        if isOpen { return .neutral }
        if let activity, let ambient = ambient(for: activity) { return ambient }
        return idleSeconds >= sleepAfter ? .sleepy : .neutral
    }

    private static func reaction(to activity: LiveActivity) -> FaceMood? {
        switch activity {
        case .capture(.screenshot): return .surprised
        // Smiling eyes, in the green every copy has.
        case .capture: return .charged
        case .shared, .downloaded: return .wink
        case .timerAlert(.focusEnded): return .celebrating
        case .timerAlert(.breakEnded): return .determined
        case .batteryAlert(.macFull): return .charged
        case .batteryAlert: return .tired
        case .ciFailed: return .upset
        case .ciPassed, .agentsDone: return .celebrating
        case .reviewRequested: return .alert
        case .update: return .happy
        case .microphone(.cannotMute): return .surprised
        case .microphone(.muted), .inUse: return nil
        case .power(let charging, _): return charging ? .charged : nil
        case .meeting(_, let startsIn): return startsIn <= meetingAlertSeconds ? .alert : nil
        case .pomodoro, .download, .ciRunning, .nowPlaying: return nil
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
