import Foundation

enum CaptureKind: Equatable {
    case text, image, screenshot
    /// ⌃⌥V stripped (or didn't need to strip) the formatting of the copied text.
    case plainText(PlainTextNotice)

    /// How long the capture wing stays up.
    var displaySeconds: TimeInterval {
        switch self {
        case .text, .image: return 2.4
        case .screenshot: return 3.2
        case .plainText: return 2
        }
    }
}

enum MicNotice: Equatable {
    case muted, cannotMute

    /// How long "Can't mute" stays up.
    static let cannotMuteSeconds: TimeInterval = 2.4
}

/// A capture device another app is using right now.
enum DeviceUse: Equatable {
    case camera, microphone
}

extension Pomodoro.Transition {
    /// How long the "phase ended" wing stays up.
    static let displaySeconds: TimeInterval = 5
}

/// Something shown in the wings of the closed notch.
enum LiveActivity: Equatable {
    case capture(CaptureKind)
    /// Files just went out with AirDrop.
    case shared(count: Int)
    /// A browser download just finished.
    case downloaded(name: String)
    /// A timer phase just ran out.
    case timerAlert(Pomodoro.Transition)
    /// An app has kept the processor busy for minutes.
    case busyApp(BusyAppAlert)
    /// A focus phase is over: what happened meanwhile.
    case missed(MissedNews)
    /// GitHub Actions runs just failed; `repo` is the newest one's.
    case ciFailed(repo: String, count: Int)
    /// Someone just asked for your review on GitHub; `repo` is the newest request's.
    case reviewRequested(repo: String, count: Int)
    /// GitHub Actions runs just passed; `repo` is the newest one's.
    case ciPassed(repo: String, count: Int)
    /// Claude sessions just stopped to ask the user something.
    case agentsWaiting(count: Int)
    /// Claude sessions just stopped working.
    case agentsDone(count: Int)
    /// Long terminal commands just ended; `program` and `duration` are the latest one's.
    case commandDone(program: String, duration: TimeInterval, count: Int = 1)
    case batteryAlert(BatteryAlert)
    /// A newer release is out (shown once per version).
    case update(version: String)
    /// The microphone is muted (stays up), or the current one can't be muted (brief).
    case microphone(MicNotice)
    /// Another app is using the camera or recording sound (stays up while it does).
    case inUse(DeviceUse)
    case power(charging: Bool, percent: Int)
    case meeting(title: String, startsIn: TimeInterval)
    case pomodoro(isFocus: Bool, remaining: TimeInterval, paused: Bool = false)
    /// `fraction` is known only for Safari downloads.
    case download(name: String, bytes: Int64, fraction: Double? = nil)
    /// GitHub Actions runs queued or in progress; `minutesLeft` only when one is, with an estimate.
    case ciRunning(count: Int, minutesLeft: Int? = nil)
    /// Music playing in Spotify or Music; the quietest activity.
    case nowPlaying(isPlaying: Bool)

    /// Lower wins.
    var priority: Int {
        switch self {
        case .capture: return 0
        case .shared: return 1
        case .downloaded: return 2
        case .timerAlert: return 3
        case .ciFailed: return 4
        case .agentsWaiting: return 5
        case .missed: return 6
        case .reviewRequested: return 7
        case .ciPassed: return 8
        case .agentsDone: return 9
        case .commandDone: return 10
        case .batteryAlert: return 11
        case .busyApp: return 12
        case .update: return 13
        case .microphone(.cannotMute): return 14
        case .microphone(.muted): return 15
        case .inUse(.camera): return 16
        case .inUse(.microphone): return 17
        case .power: return 18
        case .meeting: return 19
        case .pomodoro: return 20
        case .download: return 21
        case .ciRunning: return 22
        case .nowPlaying: return 23
        }
    }

    /// Wide activities widen the wings for a bolder animation.
    var isWide: Bool {
        switch self {
        case .capture, .shared, .timerAlert, .missed, .ciFailed, .agentsWaiting, .reviewRequested, .commandDone, .batteryAlert, .busyApp, .update, .microphone, .inUse: return true
        default: return false
        }
    }

    /// News that loses nothing by coming after a focus phase. Not a Claude session that needs an
    /// answer, a meeting, a battery, an app that is busy right now, or anything the user just did.
    var canWait: Bool {
        switch self {
        case .ciFailed, .ciPassed, .reviewRequested, .agentsDone, .commandDone, .downloaded, .update: return true
        default: return false
        }
    }

    /// One slot per kind, so a newer activity of a kind replaces the older one.
    var slot: Int { priority }
}

enum LiveActivityResolver {
    static func resolve(_ candidates: [LiveActivity]) -> LiveActivity? {
        candidates.min { $0.priority < $1.priority }
    }
}

/// Wing sizing for the closed notch.
enum ClosedLayout {
    static let wideWing: CGFloat = 72
    static let wing: CGFloat = 46

    /// A running build lasts minutes, so it sits beside the face in the eye band instead of
    /// widening the notch. Without the face there is no band, and it goes in the wings.
    static func sitsBesideFace(_ activity: LiveActivity?, eyesEnabled: Bool) -> Bool {
        guard eyesEnabled, case .ciRunning = activity else { return false }
        return true
    }

    /// What the wings show: everything that doesn't sit beside the face.
    static func wingActivity(_ activity: LiveActivity?, eyesEnabled: Bool) -> LiveActivity? {
        sitsBesideFace(activity, eyesEnabled: eyesEnabled) ? nil : activity
    }

    /// Idle wings are hidden: the eyes live in the band under the notch.
    static func wingWidth(activity: LiveActivity?) -> CGFloat {
        if let activity { return activity.isWide ? wideWing : wing }
        return 0
    }
}
