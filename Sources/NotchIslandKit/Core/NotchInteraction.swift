import Foundation

/// Pure decisions for pointer interaction with the notch.
enum NotchInteraction {
    static let hoverOpenDelay: TimeInterval = 0.12
    static let closeDelay: TimeInterval = 0.35

    enum HoverAction: Equatable {
        case none
        case scheduleOpen(TimeInterval)
        case scheduleClose(TimeInterval)
        case cancel
    }

    static func hoverAction(inside: Bool, isOpen: Bool) -> HoverAction {
        switch (inside, isOpen) {
        case (true, false): return .scheduleOpen(hoverOpenDelay)
        case (false, true): return .scheduleClose(closeDelay)
        case (true, true), (false, false): return .cancel
        }
    }

    /// Whether leaving the open notch may close it. It stays open when it was opened from
    /// the hotkey or menu and the pointer never came over it, while the user types in it,
    /// and while a drag is in flight.
    static func allowsHoverClose(enteredSinceOpen: Bool, isEditingText: Bool, mouseButtonDown: Bool, isLocked: Bool = false) -> Bool {
        !isLocked && enteredSinceOpen && !isEditingText && !mouseButtonDown
    }
}

/// Accumulates two-finger scroll deltas into discrete swipe gestures.
struct SwipeAccumulator {
    enum Direction: Equatable { case up, down, left, right }

    static let threshold: CGFloat = 22

    private var dx: CGFloat = 0
    private var dy: CGFloat = 0
    /// One direction per gesture: a long swipe changes one tab, not several.
    private var fired = false
    /// Time of the last mouse-wheel event, to tell wheel bursts apart.
    private var lastWheelTime: Double?

    /// A mouse wheel has no gesture phases: a pause this long starts a new gesture.
    static let wheelPause: Double = 0.3

    /// Feeds one scroll event. `deltaY` is negative when content moves down
    /// (fingers swipe down with natural scrolling). Returns a direction once the
    /// accumulated distance crosses the threshold, then nothing until `reset()`.
    mutating func feed(deltaX: CGFloat, deltaY: CGFloat) -> Direction? {
        guard !fired else { return nil }
        dx += deltaX
        dy += deltaY
        let direction: Direction?
        if abs(dy) >= Self.threshold, abs(dy) >= abs(dx) {
            direction = dy < 0 ? .down : .up
        } else if abs(dx) >= Self.threshold {
            direction = dx > 0 ? .right : .left
        } else {
            direction = nil
        }
        if direction != nil { fired = true }
        return direction
    }

    /// Feeds one event from a device without gesture phases (a mouse wheel), at `time` seconds.
    mutating func feedWheel(deltaX: CGFloat, deltaY: CGFloat, time: Double) -> Direction? {
        if let last = lastWheelTime, time - last > Self.wheelPause { reset() }
        lastWheelTime = time
        return feed(deltaX: deltaX, deltaY: deltaY)
    }

    /// Call when a new gesture begins.
    mutating func reset() {
        dx = 0
        dy = 0
        fired = false
    }
}
