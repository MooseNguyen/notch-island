import AppKit

/// Knows whether anyone can see the screens: they are awake and this session is unlocked and
/// in front. Whatever polls asks it, so the Mac isn't kept busy behind a lock screen.
final class ScreenActivity {
    enum Event {
        case slept, woke, locked, unlocked
    }

    private(set) var isActive = true

    private var asleep = false
    private var locked = false
    private var handlers: [(Bool) -> Void] = []
    private var wakeHandlers: [() -> Void] = []
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    deinit {
        observers.forEach { $0.center.removeObserver($0.token) }
    }

    /// Follows sleep, lock and fast user switching from now on.
    func start() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        let events: [(NotificationCenter, Notification.Name, Event)] = [
            (workspace, NSWorkspace.screensDidSleepNotification, .slept),
            (workspace, NSWorkspace.screensDidWakeNotification, .woke),
            (workspace, NSWorkspace.sessionDidResignActiveNotification, .locked),
            (workspace, NSWorkspace.sessionDidBecomeActiveNotification, .unlocked),
            (distributed, Notification.Name("com.apple.screenIsLocked"), .locked),
            (distributed, Notification.Name("com.apple.screenIsUnlocked"), .unlocked),
        ]
        observers = events.map { center, name, event in
            (center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.handle(event) })
        }
    }

    /// Calls `handler` with the new `isActive` each time it changes, for as long as this lives.
    func onChange(_ handler: @escaping (Bool) -> Void) {
        handlers.append(handler)
    }

    /// Calls `handler` each time the screens wake, also when that is to the lock screen.
    func onWake(_ handler: @escaping () -> Void) {
        wakeHandlers.append(handler)
    }

    func handle(_ event: Event) {
        switch event {
        case .slept: asleep = true
        case .woke: asleep = false
        case .locked: locked = true
        case .unlocked: locked = false
        }
        if event == .woke { wakeHandlers.forEach { $0() } }
        let isActive = !asleep && !locked
        guard isActive != self.isActive else { return }
        self.isActive = isActive
        handlers.forEach { $0(isActive) }
    }
}
