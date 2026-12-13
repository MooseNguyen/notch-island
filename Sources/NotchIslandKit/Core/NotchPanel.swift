import AppKit

/// Borderless, non-activating panel that floats over the notch on every Space.
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
    }

    // Text fields (quick notes, JSON) need key status; the panel stays non-activating
    // so the frontmost app keeps its menu bar and focus until the user clicks in here.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
