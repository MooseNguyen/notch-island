import AppKit
import os

/// Lists and runs the user's shortcuts through Apple's `/usr/bin/shortcuts`, which needs no
/// permission. A shortcut may itself ask for access when it runs; that prompt is macOS's.
final class ShortcutsService: ObservableObject {
    /// nil until the first list arrives (or when listing failed).
    @Published private(set) var items: [ShortcutItem]?
    @Published private(set) var running: Set<String> = []
    /// Shown briefly under the row after a shortcut fails.
    @Published private(set) var failure: String?

    private let settings: AppSettings
    private let queue = DispatchQueue(label: "dev.notchisland.shortcuts", qos: .userInitiated)
    private let log = Logger(subsystem: "dev.notchisland.app", category: "shortcuts")

    static let executable = "/usr/bin/shortcuts"
    static let listCommand = Command(executable: executable, arguments: ["list", "--show-identifiers"], timeout: 10)
    static let failureDisplaySeconds: TimeInterval = 4

    init(settings: AppSettings) {
        self.settings = settings
    }

    /// Only identifiers are run, so a name can never be read as an option.
    static func runArguments(id: String) -> [String]? {
        ShortcutList.isIdentifier(id) ? ["run", id] : nil
    }

    var pinned: [ShortcutItem] {
        ShortcutPins.shown(settings.pinnedShortcuts, available: items ?? [])
    }

    func reload() {
        queue.async { [weak self] in
            let output = CommandRunner.run(Self.listCommand)
            DispatchQueue.main.async {
                guard let self else { return }
                guard let output else {
                    self.log.error("Listing shortcuts failed")
                    return
                }
                let items = ShortcutList.items(from: output)
                self.items = items
                // Only drop pins after a successful list, never because listing failed.
                let pins = ShortcutPins.pruned(self.settings.pinnedShortcuts, available: items)
                if pins != self.settings.pinnedShortcuts { self.settings.pinnedShortcuts = pins }
            }
        }
    }

    func isPinned(_ item: ShortcutItem) -> Bool {
        settings.pinnedShortcuts.contains(item.id)
    }

    var canPinMore: Bool { settings.pinnedShortcuts.count < ShortcutPins.limit }

    func togglePin(_ item: ShortcutItem) {
        objectWillChange.send()
        settings.pinnedShortcuts = isPinned(item)
            ? ShortcutPins.unpinning(item.id, from: settings.pinnedShortcuts)
            : ShortcutPins.pinning(item.id, to: settings.pinnedShortcuts)
    }

    /// Runs in the background with no time limit: a shortcut may wait for the user.
    func run(_ item: ShortcutItem) {
        guard !running.contains(item.id), let arguments = Self.runArguments(id: item.id) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] finished in
            let succeeded = finished.terminationReason == .exit && finished.terminationStatus == 0
            DispatchQueue.main.async { self?.finish(item, succeeded: succeeded) }
        }
        do {
            try process.run()
            running.insert(item.id)
        } catch {
            finish(item, succeeded: false)
        }
    }

    func openShortcutsApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.shortcuts") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func finish(_ item: ShortcutItem, succeeded: Bool) {
        running.remove(item.id)
        guard !succeeded else { return }
        log.error("A shortcut didn't finish")
        let message = ShortcutPins.failureMessage(name: item.name)
        failure = message
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.failureDisplaySeconds) { [weak self] in
            if self?.failure == message { self?.failure = nil }
        }
    }
}
