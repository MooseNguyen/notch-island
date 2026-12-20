import AppKit
import Observation

/// How often to look for the Accessibility permission while it is missing; macOS sends no
/// notification. Often at first, when someone may be in System Settings, then rarely.
enum PermissionPolling {
    static func interval(waitedFor seconds: TimeInterval) -> TimeInterval {
        seconds < 60 ? 2 : 30
    }
}

/// Takes the volume and brightness keys before macOS does, so its overlay never appears.
/// It subscribes to system-defined events only: typed keys never reach it.
@Observable
final class MediaKeyInterceptor {
    enum State: Equatable {
        case off, needsPermission, active
    }

    private(set) var state: State = .off

    private static let eventMask = CGEventMask(1) << CGEventMask(NSEvent.EventType.systemDefined.rawValue)

    private let handle: (MediaKeyEvent) -> Bool
    @ObservationIgnored private var filter = MediaKeyFilter()
    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var source: CFRunLoopSource?
    @ObservationIgnored private var permissionTimer: Timer?
    /// When the wait began, or was last hurried up (system uptime).
    @ObservationIgnored private var waitingSince: TimeInterval = 0
    @ObservationIgnored private var settingsObserver: ValueObserver<Bool>?

    /// - Parameter handle: applies a press; false returns the key to macOS.
    init(handle: @escaping (MediaKeyEvent) -> Bool) {
        self.handle = handle
    }

    deinit { turnOff() }

    /// Follows the settings from now on. Never asks for the permission by itself.
    func start(settings: AppSettings) {
        let wanted = { settings.hudEnabled && settings.hidesSystemHUD }
        let follow: (Bool) -> Void = { [weak self] wanted in
            if wanted { self?.turnOn() } else { self?.turnOff() }
        }
        follow(wanted())
        settingsObserver = ValueObserver(wanted, onChange: follow)
    }

    /// Shows the macOS prompt that leads to the Accessibility list (nothing once allowed).
    func requestPermission() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        checkSoon()
    }

    func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
        checkSoon()
    }

    /// The permission is likely to be given soon: look often again for a minute.
    func checkSoon() {
        guard state == .needsPermission else { return }
        waitingSince = ProcessInfo.processInfo.systemUptime
        scheduleCheck()
    }

    private func turnOn() {
        guard tap == nil else { return }
        if AXIsProcessTrusted(), installTap() {
            permissionTimer?.invalidate()
            permissionTimer = nil
            state = .active
        } else {
            waitForPermission()
        }
    }

    private func turnOff() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        removeTap()
        state = .off
    }

    private func waitForPermission() {
        if state != .needsPermission {
            state = .needsPermission
            waitingSince = ProcessInfo.processInfo.systemUptime
        }
        scheduleCheck()
    }

    private func scheduleCheck() {
        permissionTimer?.invalidate()
        let interval = PermissionPolling.interval(waitedFor: ProcessInfo.processInfo.systemUptime - waitingSince)
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            self?.turnOn()
        }
        timer.tolerance = interval / 4
        permissionTimer = timer
    }

    private func installTap() -> Bool {
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let interceptor = Unmanaged<MediaKeyInterceptor>.fromOpaque(context).takeUnretainedValue()
            return interceptor.receive(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        // Unretained is safe: the tap is removed in `deinit`, on the main thread it runs on.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: Self.eventMask, callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    private func removeTap() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        source = nil
        tap = nil
        filter = MediaKeyFilter()
    }

    /// Returns whether to swallow the event.
    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recover()
            return false
        }
        guard let event = NSEvent(cgEvent: event), event.type == .systemDefined,
              let key = MediaKeyEvent(subtype: event.subtype.rawValue, data1: event.data1, modifiers: event.modifierFlags) else { return false }
        return filter.swallows(key, handle: handle)
    }

    /// macOS turns a tap off when it answers too slowly or the permission is taken away.
    private func recover() {
        if AXIsProcessTrusted(), let tap {
            CGEvent.tapEnable(tap: tap, enable: true)
        } else {
            removeTap()
            waitForPermission()
        }
    }
}
