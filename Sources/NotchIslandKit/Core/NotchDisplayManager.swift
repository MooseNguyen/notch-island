import AppKit
import Carbon
import Combine

/// Keeps one notch per display (or just one, per Settings), rebuilt when displays change,
/// and owns what they share: the pointer monitor, and the toggle hotkey, which acts on the
/// display under the pointer.
final class NotchDisplayManager {
    private let environment: AppEnvironment
    /// In display order; the first is the notched or primary display.
    private var controllers: [(display: CGDirectDisplayID, controller: NotchWindowController)] = []
    /// One for all displays: each event goes to every notch.
    private lazy var inputMonitor = InputMonitor { [weak self] event in
        self?.controllers.forEach { $0.controller.handle(event) }
    }
    private var hotKey: HotKey?
    private var screenObserver: NSObjectProtocol?
    private var settingObserver: AnyCancellable?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func start() {
        rebuild(allDisplays: environment.settings.showOnAllDisplays)
        inputMonitor.start()

        hotKey = HotKey(keyCode: kVK_ANSI_N, modifiers: controlKey | optionKey) { [weak self] in
            self?.toggle()
        }
        environment.hotKeyAvailable = hotKey != nil

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.rebuild(allDisplays: self.environment.settings.showOnAllDisplays)
        }
        // @Published sends before the property changes, so use the value it sends.
        settingObserver = environment.settings.$showOnAllDisplays.dropFirst().sink { [weak self] allDisplays in
            DispatchQueue.main.async { self?.rebuild(allDisplays: allDisplays) }
        }
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    /// Opens or closes the notch on the display under the pointer.
    func toggle() {
        let frames = controllers.map(\.controller.screen.frame)
        let index = NotchMetrics.screenIndex(containing: NSEvent.mouseLocation, frames: frames) ?? 0
        guard controllers.indices.contains(index) else { return }
        controllers[index].controller.toggle()
    }

    /// Keeps the controllers of displays that are still there, adds new ones, stops the rest.
    private func rebuild(allDisplays: Bool) {
        let screens = NSScreen.screens
        let wanted = NotchMetrics.targetScreenIndices(safeAreaTops: screens.map(\.safeAreaInsets.top), allDisplays: allDisplays)
        var remaining = controllers
        var next: [(display: CGDirectDisplayID, controller: NotchWindowController)] = []
        for index in wanted {
            let screen = screens[index]
            guard let display = screen.displayID else { continue }
            if let existing = remaining.firstIndex(where: { $0.display == display }) {
                let controller = remaining.remove(at: existing).controller
                controller.move(to: screen)
                next.append((display, controller))
            } else {
                let controller = NotchWindowController(screen: screen, environment: environment)
                controller.start()
                next.append((display, controller))
            }
        }
        remaining.forEach { $0.controller.stop() }
        controllers = next
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
