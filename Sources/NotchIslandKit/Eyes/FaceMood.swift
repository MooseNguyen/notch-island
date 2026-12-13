import Foundation

/// The expression of the little face under the notch.
enum FaceMood: Equatable {
    case neutral, happy, surprised, sleepy

    /// Without pointer movement for this long, the closed face dozes off.
    static let sleepAfter: TimeInterval = 60

    /// A copy or screenshot beats everything; an open notch is happy and never sleeps.
    static func resolve(isOpen: Bool, capturing: Bool, idleSeconds: TimeInterval) -> FaceMood {
        if capturing { return .surprised }
        if isOpen { return .happy }
        return idleSeconds >= sleepAfter ? .sleepy : .neutral
    }
}
