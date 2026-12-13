import AppKit

/// Watches pointer events both inside and outside the app.
/// Global monitors see events sent to other apps; local ones see events sent to the panel.
final class InputMonitor {
    private var monitors: [Any] = []
    private let handler: (NSEvent) -> Void

    static let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .leftMouseDragged, .scrollWheel]

    init(handler: @escaping (NSEvent) -> Void) {
        self.handler = handler
    }

    func start() {
        guard monitors.isEmpty else { return }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: Self.mask, handler: { [weak self] event in
            self?.handler(event)
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: Self.mask, handler: { [weak self] event in
            self?.handler(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    deinit { stop() }
}
