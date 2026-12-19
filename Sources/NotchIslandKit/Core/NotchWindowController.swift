import AppKit
import Combine
import SwiftUI

/// Owns one display's notch panel: positions it on that display, turns pointer events into
/// open/close/tab actions, and keeps mouse pass-through in sync. `NotchDisplayManager` keeps
/// one per display.
final class NotchWindowController {
    private let model = NotchViewModel()
    private let environment: AppEnvironment
    private let panel: NotchPanel
    private var inputMonitor: InputMonitor?
    private var pendingHover: DispatchWorkItem?
    private var swipe = SwipeAccumulator()
    private var eyesObserver: AnyCancellable?
    private var hudObserver: AnyCancellable?
    private(set) var screen: NSScreen
    /// Set once the pointer is over the open notch, so a hotkey/menu open isn't closed by a twitch.
    private var enteredSinceOpen = false

    /// Extra room around the open notch for the drop shadow.
    private static let shadowPadding: CGFloat = 24
    static let earRadius: CGFloat = 8

    init(screen: NSScreen, environment: AppEnvironment) {
        self.screen = screen
        self.environment = environment
        panel = NotchPanel(contentRect: .zero)
        let root = NotchRootView(model: model, environment: environment, onSettings: { [weak self] in
            self?.close()
            environment.openSettings()
        })
        panel.contentView = NSHostingView(rootView: root)
    }

    func start() {
        layout()
        panel.orderFrontRegardless()

        inputMonitor = InputMonitor { [weak self] event in self?.handle(event) }
        inputMonitor?.start()

        eyesObserver = environment.settings.$eyesEnabled.sink { [weak self] enabled in
            self?.model.eyesEnabled = enabled
        }
        hudObserver = environment.hud.$visible.map { $0 != nil }.removeDuplicates().sink { [weak self] visible in
            self?.model.hudVisible = visible
        }
    }

    /// The display was resized or moved: follow it.
    func move(to screen: NSScreen) {
        self.screen = screen
        layout()
    }

    /// The display went away or no longer gets a notch.
    func stop() {
        close()
        inputMonitor?.stop()
        inputMonitor = nil
        eyesObserver = nil
        hudObserver = nil
        panel.orderOut(nil)
    }

    // MARK: - Layout

    func layout() {
        model.screenFrame = screen.frame
        model.notchSize = NotchMetrics.notchSize(
            screenFrame: screen.frame,
            safeAreaTop: screen.safeAreaInsets.top,
            auxLeft: screen.auxiliaryTopLeftArea,
            auxRight: screen.auxiliaryTopRightArea,
            menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY
        )
        let panelSize = CGSize(
            width: NotchMetrics.maxContentSize.width + 2 * (Self.earRadius + Self.shadowPadding),
            height: NotchMetrics.openHeight(notchHeight: model.notchSize.height, contentHeight: NotchMetrics.maxContentSize.height)
                + Self.shadowPadding
        )
        panel.setFrame(NotchMetrics.panelFrame(screenFrame: screen.frame, contentSize: panelSize), display: true)
    }

    /// The area, in screen coordinates, that counts as "on the notch".
    private func hotZone() -> CGRect {
        let size = model.shapeSize(earRadius: Self.earRadius)
        // Grow upward by a point so the very top pixel row still counts.
        return NotchMetrics.panelFrame(screenFrame: screen.frame, contentSize: size)
            .insetBy(dx: 0, dy: -1)
    }

    // MARK: - Events

    private func handle(_ event: NSEvent) {
        let location = NSEvent.mouseLocation
        let inside = hotZone().contains(location)

        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            if model.eyesEnabled { model.trackPointer(location, time: event.timestamp) }
            handleHover(inside: inside, dragging: event.type == .leftMouseDragged)
        case .leftMouseDown:
            if inside, !model.isOpen {
                open()
            } else if !inside, model.isOpen, !model.isLocked {
                close()
            }
        case .scrollWheel:
            guard inside, event.hasPreciseScrollingDeltas else { return }
            handleScroll(event, location: location)
        default:
            break
        }
    }

    private func handleHover(inside: Bool, dragging: Bool) {
        // Dragging a file onto the closed notch always opens it so it can take the drop.
        if !model.isOpen, !environment.settings.openOnHover, !dragging {
            // Looking is enough to dismiss the check marks, even if it doesn't open the notch.
            if inside { environment.activities.clearFinished() }
            return
        }
        if inside, model.isOpen { enteredSinceOpen = true }
        switch NotchInteraction.hoverAction(inside: inside, isOpen: model.isOpen) {
        case .scheduleOpen(let delay):
            guard pendingHover == nil else { return }
            schedule(after: delay) { [weak self] in self?.open() }
        case .scheduleClose(let delay):
            guard pendingHover == nil, NotchInteraction.allowsHoverClose(
                enteredSinceOpen: enteredSinceOpen,
                isEditingText: isEditingText,
                mouseButtonDown: NSEvent.pressedMouseButtons & 1 != 0,
                isLocked: model.isLocked
            ) else { return }
            schedule(after: delay) { [weak self] in self?.close() }
        case .cancel:
            cancelPendingHover()
        case .none:
            break
        }
    }

    private func handleScroll(_ event: NSEvent, location: CGPoint) {
        // Coasting after the fingers lift is not part of the gesture; it could switch tabs twice.
        guard event.momentumPhase.isEmpty else { return }
        // Convert to finger direction regardless of the natural-scrolling setting.
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? -1 : 1
        let dx = -sign * event.scrollingDeltaX, dy = sign * event.scrollingDeltaY
        let found: SwipeAccumulator.Direction?
        if event.phase.isEmpty {
            // A mouse wheel: no gesture phases, so pauses separate gestures.
            found = swipe.feedWheel(deltaX: dx, deltaY: dy, time: event.timestamp)
        } else {
            if event.phase == .began { swipe.reset() }
            found = swipe.feed(deltaX: dx, deltaY: dy)
        }
        guard let direction = found else { return }
        if !model.isOpen {
            if direction == .down { open() }
            return
        }
        switch direction {
        case .left: model.cycleTab(by: -1, within: environment.settings.enabledTabs)
        case .right: model.cycleTab(by: 1, within: environment.settings.enabledTabs)
        case .up:
            // Only above the tab content, so scrolling a list never closes the notch.
            let chromeHeight = NotchMetrics.openHeight(notchHeight: model.notchSize.height, contentHeight: 0)
            if location.y >= screen.frame.maxY - chromeHeight { close() }
        case .down:
            break
        }
    }

    /// True while a text field or editor in the panel has the keyboard.
    private var isEditingText: Bool {
        panel.isKeyWindow && panel.firstResponder is NSTextView
    }

    private func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) {
        let work = DispatchWorkItem { [weak self] in
            self?.pendingHover = nil
            action()
        }
        pendingHover = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelPendingHover() {
        pendingHover?.cancel()
        pendingHover = nil
    }

    // MARK: - Open / close

    func open() {
        cancelPendingHover()
        guard !model.isOpen else { return }
        if !environment.settings.enabledTabs.contains(model.selectedTab),
           let first = environment.settings.enabledTabs.first {
            model.selectedTab = first
        }
        enteredSinceOpen = hotZone().contains(NSEvent.mouseLocation)
        model.isOpen = true
        model.react(.greeting)
        environment.activities.clearFinished()
        panel.ignoresMouseEvents = false
    }

    func close() {
        cancelPendingHover()
        guard model.isOpen else { return }
        model.isOpen = false
        model.clearReaction()
        // What finished while it was open has been seen.
        environment.activities.clearFinished()
        // A lock lasts one opening, so the next hover-open behaves normally.
        model.isLocked = false
        panel.ignoresMouseEvents = true
        if panel.isKeyWindow {
            // The panel is non-activating, so the user's app is still active; re-ordering the
            // panel makes the window server hand key status back to that app's window.
            panel.makeFirstResponder(nil)
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }

    func toggle() {
        model.isOpen ? close() : open()
    }
}
