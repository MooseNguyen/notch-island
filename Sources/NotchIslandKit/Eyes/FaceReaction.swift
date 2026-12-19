import SwiftUI

/// What the face does for a moment when something is done in the open notch.
enum FaceReaction: Equatable {
    /// The notch just opened.
    case greeting
    /// Another tab was picked: -1 looks left, 1 right.
    case looking(CGFloat)
    case saved
    /// Something was deleted or stopped.
    case removed
    case timerStarted
    case musicControlled
    /// Files were dropped in the Tray.
    case ate
    case lockToggled
    case failed

    var seconds: TimeInterval {
        switch self {
        case .looking: return 0.6
        case .lockToggled: return 0.9
        case .removed: return 1
        case .saved, .timerStarted, .ate: return 1.5
        case .musicControlled, .failed: return 1.8
        case .greeting: return 3
        }
    }

    var mood: FaceMood {
        switch self {
        case .greeting: return .happy
        case .looking: return .neutral
        case .saved: return .wink
        case .removed: return .refusing
        case .timerStarted: return .determined
        case .musicControlled: return .grooving
        case .ate: return .eating
        case .lockToggled: return .squinting
        case .failed: return .upset
        }
    }

    /// A greeting or a glance only fills a quiet moment; the others answer something the user
    /// did, and a glance must not cut them short (dropping a file also switches to the Tray).
    var isAnswer: Bool {
        switch self {
        case .greeting, .looking: return false
        default: return true
        }
    }
}

private struct ReactKey: EnvironmentKey {
    static let defaultValue: (FaceReaction) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Makes the face of this notch react to something done inside it.
    var react: (FaceReaction) -> Void {
        get { self[ReactKey.self] }
        set { self[ReactKey.self] = newValue }
    }
}
