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

    /// Visible screenshot files in `folder` whose paths are not in `seen`, sorted by name.
    /// Hidden files are skipped: macOS writes a screenshot under a dot-name, then renames it.
    static func newScreenshots(in folder: URL, excluding seen: Set<String>) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.sorted()
            .filter { !$0.hasPrefix(".") }
            .map { folder.appendingPathComponent($0) }
            .filter { !seen.contains($0.path) && getxattr($0.path, captureAttribute, nil, 0, 0, 0) >= 0 }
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

    private var folder: URL?
    private var source: DispatchSourceFileSystemObject?
    private var seen = Set<String>()
    private var handlers: [(URL) -> Void] = []
    private let log = Logger(subsystem: "dev.notchisland.app", category: "screenshots")

    func onScreenshot(_ handler: @escaping (URL) -> Void) {
        handlers.append(handler)
    }

    func start() {
        let configured = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
        let folder = URL(fileURLWithPath: ScreenshotScan.folderPath(configured: configured, home: NSHomeDirectory()), isDirectory: true)
        self.folder = folder
        // Screenshots already there are not new.
        seen = Set(ScreenshotScan.newScreenshots(in: folder, excluding: []).map(\.path))

        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else {
            log.error("Cannot watch the screenshot folder (errno \(errno, privacy: .public))")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            self?.scan()
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay) { self?.scan() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    deinit {
        source?.cancel()
    }

    private func scan() {
        guard let folder else { return }
        for url in ScreenshotScan.newScreenshots(in: folder, excluding: seen) {
            seen.insert(url.path)
            handlers.forEach { $0(url) }
        }
    }
}
