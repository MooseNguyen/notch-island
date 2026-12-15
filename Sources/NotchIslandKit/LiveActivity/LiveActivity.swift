import Foundation

enum CaptureKind: Equatable {
    case text, image, screenshot

    /// How long the capture wing stays up.
    var displaySeconds: TimeInterval {
        switch self {
        case .text, .image: return 2.4
        case .screenshot: return 3.2
        }
    }
}

extension Pomodoro.Transition {
    /// How long the "phase ended" wing stays up.
    static let displaySeconds: TimeInterval = 5
}

/// Something shown in the wings of the closed notch.
enum LiveActivity: Equatable {
    case capture(CaptureKind)
    /// A timer phase just ran out.
    case timerAlert(Pomodoro.Transition)
    case power(charging: Bool, percent: Int)
    case meeting(title: String, startsIn: TimeInterval)
    case pomodoro(isFocus: Bool, remaining: TimeInterval)
    /// `fraction` is known only for Safari downloads.
    case download(name: String, bytes: Int64, fraction: Double? = nil)

    /// Lower wins.
    var priority: Int {
        switch self {
        case .capture: return 0
        case .timerAlert: return 1
        case .power: return 2
        case .meeting: return 3
        case .pomodoro: return 4
        case .download: return 5
        }
    }

    /// Wide activities widen the wings for a bolder animation.
    var isWide: Bool {
        switch self {
        case .capture, .timerAlert: return true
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

extension LiveActivity {
    var isCapture: Bool {
        if case .capture = self { return true }
        return false
    }
}

/// Wing sizing for the closed notch.
enum ClosedLayout {
    static let wideWing: CGFloat = 72
    static let wing: CGFloat = 46

    /// Idle wings are hidden: the eyes live in the band under the notch.
    static func wingWidth(activity: LiveActivity?, hudVisible: Bool) -> CGFloat {
        if hudVisible { return wing }
        if let activity { return activity.isWide ? wideWing : wing }
        return 0
    }
}
