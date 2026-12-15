import Foundation
import os
import ServiceManagement

enum LoginItemStatus: Equatable {
    case enabled, disabled
    /// Registered, but the user turned it off in System Settings → General → Login Items.
    case requiresApproval
}

/// The system's list of apps that open at login.
protocol LoginItemRegistry: AnyObject {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
}

/// The real registry: this app as a login item, via ServiceManagement.
/// macOS remembers the app's location, so moving the app means turning it on again.
final class MainAppLoginItem: LoginItemRegistry {
    var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        default: return .disabled
        }
    }

    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
}

/// The "Open at login" switch. The system is the source of truth, so the switch follows
/// changes made in System Settings once `refresh()` runs.
final class LaunchAtLogin: ObservableObject {
    enum Problem: Equatable {
        case needsApproval, failed

        var message: String {
            switch self {
            case .needsApproval: return "Allow NotchIsland in System Settings → General → Login Items."
            case .failed: return "Couldn't change this. Try again, or move the app to Applications first."
            }
        }
    }

    @Published private(set) var isEnabled = false
    @Published private(set) var problem: Problem?

    private let registry: LoginItemRegistry
    private let log = Logger(subsystem: "dev.notchisland.app", category: "login-item")

    init(registry: LoginItemRegistry = MainAppLoginItem()) {
        self.registry = registry
        refresh()
    }

    func refresh() {
        let status = registry.status
        isEnabled = status == .enabled
        problem = status == .requiresApproval ? .needsApproval : nil
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled { try registry.register() } else { try registry.unregister() }
            refresh()
        } catch {
            log.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
            refresh()
            problem = .failed
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
