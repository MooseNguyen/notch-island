import Foundation
import os

/// Finds screenshots in the folder macOS saves them to.
enum ScreenshotScan {
    /// macOS tags every screenshot file with this extended attribute.
    static let captureAttribute = "com.apple.metadata:kMDItemIsScreenCapture"

    /// The screenshot folder from the system's screenshot settings, or ~/Desktop by default.
    static func folderPath(configured: String?, home: String) -> String {
        let trimmed = configured?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !trimmed.isEmpty else { return home + "/Desktop" }
        let expanded = trimmed.hasPrefix("~") ? home + trimmed.dropFirst() : trimmed
        return expanded.count > 1 && expanded.hasSuffix("/") ? String(expanded.dropLast()) : expanded
    }

    static func systemFolder() -> URL {
        let configured = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
        return URL(fileURLWithPath: folderPath(configured: configured, home: NSHomeDirectory()), isDirectory: true)
    }

    /// Visible screenshot files in `folder` whose paths are not in `seen`, sorted by name.
    /// Hidden files are skipped: macOS writes a screenshot under a dot-name, then renames it.
    static func newScreenshots(in folder: URL, excluding seen: Set<String>) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.sorted()
            .filter { !$0.hasPrefix(".") }
            .map { folder.appendingPathComponent($0) }
            .filter { !seen.contains($0.path) && getxattr($0.path, captureAttribute, nil, 0, 0, 0) >= 0 }
    }

    /// Screenshots in `folder` from before `date`. One with no known creation date counts as old.
    static func screenshots(in folder: URL, createdBefore date: Date) -> [URL] {
        newScreenshots(in: folder, excluding: []).filter { url in
            let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
            return (created ?? .distantPast) < date
        }
    }
}

/// Reports new screenshots by watching the screenshot folder.
///
/// Spotlight can't be used: macOS hides files in protected folders such as the Desktop from
/// Spotlight queries of apps without access, and never asks. Reading the folder directly makes
/// macOS show its one-time "access the Desktop folder" prompt instead.
final class ScreenshotWatcher {
    /// A second look after each change, in case the tag lands just after the file appears.
    static let settleDelay: TimeInterval = 1

    private let folder: URL
    private let openFolder: (URL) throws -> Int32
    private var source: DispatchSourceFileSystemObject?
    private var seen = Set<String>()
    private var handlers: [(URL) -> Void] = []
    private let log = Logger(subsystem: "dev.notchisland.app", category: "screenshots")

    init(folder: URL = ScreenshotScan.systemFolder(), openFolder: @escaping (URL) throws -> Int32 = FolderAccess.open) {
        self.folder = folder
        self.openFolder = openFolder
    }

    func onScreenshot(_ handler: @escaping (URL) -> Void) {
        handlers.append(handler)
    }

    /// Returns at once: the first read of the folder happens in the background, because it waits
    /// for as long as macOS's permission prompt is up. A screenshot taken during that wait is
    /// reported when it ends, so it still reaches the tray.
    func start() {
        let startedAt = Date()
        DispatchQueue.global(qos: .utility).async { [weak self, folder, openFolder] in
            let result = Result {
                let descriptor = try openFolder(folder)
                return (descriptor: descriptor, existing: ScreenshotScan.screenshots(in: folder, createdBefore: startedAt))
            }
            DispatchQueue.main.async {
                switch result {
                case .success(let opened):
                    guard let self else {
                        close(opened.descriptor)
                        return
                    }
                    self.seen = Set(opened.existing.map(\.path))
                    self.watch(opened.descriptor)
                case .failure(let error):
                    self?.log.error("Cannot watch the screenshot folder: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private func watch(_ descriptor: Int32) {
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in self?.scanNowAndOnceSettled() }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
        // Changes made before the source was listening send no event.
        scanNowAndOnceSettled()
    }

    deinit {
        source?.cancel()
    }

    private func scanNowAndOnceSettled() {
        scan()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay) { [weak self] in self?.scan() }
    }

    private func scan() {
        for url in ScreenshotScan.newScreenshots(in: folder, excluding: seen) {
            seen.insert(url.path)
            handlers.forEach { $0(url) }
        }
    }
}
