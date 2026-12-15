import Testing
@testable import NotchIslandKit

private struct LoginItemFailure: Error {}

/// A stand-in for macOS's login item registry.
private final class FakeLoginItem: LoginItemRegistry {
    var status: LoginItemStatus
    var failNext = false
    private(set) var calls: [String] = []

    init(status: LoginItemStatus) { self.status = status }

    func register() throws {
        calls.append("register")
        if failNext { throw LoginItemFailure() }
        status = .enabled
    }

    func unregister() throws {
        calls.append("unregister")
        if failNext { throw LoginItemFailure() }
        status = .disabled
    }
}

struct LaunchAtLoginTests {
    @Test func readsTheSystemState() {
        #expect(LaunchAtLogin(registry: FakeLoginItem(status: .enabled)).isEnabled)
        #expect(!LaunchAtLogin(registry: FakeLoginItem(status: .disabled)).isEnabled)
    }

    @Test func turningOnAndOff() {
        let registry = FakeLoginItem(status: .disabled)
        let login = LaunchAtLogin(registry: registry)
        login.setEnabled(true)
        #expect(login.isEnabled && login.problem == nil)
        login.setEnabled(false)
        #expect(!login.isEnabled)
        #expect(registry.calls == ["register", "unregister"])
    }

    @Test func failureIsShownAndStaysOff() {
        let registry = FakeLoginItem(status: .disabled)
        registry.failNext = true
        let login = LaunchAtLogin(registry: registry)
        login.setEnabled(true)
        #expect(!login.isEnabled)
        #expect(login.problem == .failed)
    }

    @Test func needsApprovalInSystemSettings() {
        let login = LaunchAtLogin(registry: FakeLoginItem(status: .requiresApproval))
        #expect(!login.isEnabled)
        #expect(login.problem == .needsApproval)
    }

    @Test func picksUpChangesMadeInSystemSettings() {
        let registry = FakeLoginItem(status: .enabled)
        let login = LaunchAtLogin(registry: registry)
        registry.status = .disabled
        login.refresh()
        #expect(!login.isEnabled)
    }
}
