import Foundation
import os

/// Pure helpers for spotting in-progress browser downloads.
enum DownloadScan {
    static let partialExtensions: Set<String> = ["crdownload", "download", "part"]

    static func partialNames(in names: [String]) -> [String] {
        names.filter { name in
            !name.hasPrefix(".") && partialExtensions.contains((name as NSString).pathExtension.lowercased())
        }
    }

    /// Browsers keep failed or paused downloads around; only files written recently count.
    static let activeWindow: TimeInterval = 60

    static func isActive(modified: Date, now: Date) -> Bool {
        now.timeIntervalSince(modified) <= activeWindow
    }

    static func displayName(_ partialName: String) -> String {
        (partialName as NSString).deletingPathExtension
    }

    /// The finished file a partial download turned into, if it is there (a cancelled
    /// download leaves nothing behind).
    static func finishedName(for partialName: String, in names: [String]) -> String? {
        let name = displayName(partialName)
        return names.contains(name) ? name : nil
    }

    static let doneDisplaySeconds: TimeInterval = 2.4
}

/// Safari keeps an Info.plist inside each `.download` bundle with the bytes received and the
/// expected total. Chromium browsers (`.crdownload`) and Firefox (`.part`) record no total.
enum SafariDownload {
    static func fraction(infoPlist data: Data) -> Double? {
        guard let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let total = (info["DownloadEntryProgressTotalToLoad"] as? NSNumber)?.doubleValue, total > 0,
              let soFar = (info["DownloadEntryProgressBytesSoFar"] as? NSNumber)?.doubleValue else { return nil }
        return min(1, max(0, soFar / total))
    }

    static func fraction(of bundle: URL) -> Double? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Info.plist")) else { return nil }
        return fraction(infoPlist: data)
    }
}

/// Watches ~/Downloads for partial files and shows the newest one's size in the wings.
/// Idle cost is a file-system event source; it only polls while a download is in flight.
final class DownloadWatcher {
    private let activities: LiveActivityCenter
    private let directory: URL
    private let openFolder: (URL) throws -> Int32
    private var source: DispatchSourceFileSystemObject?
    private var pollTimer: Timer?
    private var shownExample: LiveActivity?
    private var shownPartialName: String?
    private let log = Logger(subsystem: "dev.notchisland.app", category: "downloads")

    static let pollInterval: TimeInterval = 1

    init(activities: LiveActivityCenter,
         directory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads"),
         openFolder: @escaping (URL) throws -> Int32 = FolderAccess.open) {
        self.activities = activities
        self.directory = directory
        self.openFolder = openFolder
    }

    /// Returns at once: the first read of the folder happens in the background, because it waits
    /// for as long as macOS's permission prompt is up.
    func start() {
        DispatchQueue.global(qos: .utility).async { [weak self, directory, openFolder] in
            let result = Result { try openFolder(directory) }
            DispatchQueue.main.async {
                switch result {
                case .success(let descriptor):
                    guard let self else {
                        close(descriptor)
                        return
                    }
                    self.watch(descriptor)
                case .failure(let error):
                    self?.log.error("Cannot watch the Downloads folder: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private func watch(_ descriptor: Int32) {
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in self?.scan() }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
        scan()
    }

    deinit {
        source?.cancel()
        pollTimer?.invalidate()
    }

    private func scan() {
        let fileManager = FileManager.default
        let now = Date()
        let names = (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? []
        let partial = DownloadScan.partialNames(in: names).compactMap { name -> (String, Int64, Date)? in
            let url = directory.appendingPathComponent(name)
            guard let (size, modified) = Self.sizeAndModification(of: url),
                  DownloadScan.isActive(modified: modified, now: now) else { return nil }
            return (name, size, modified)
        }
        guard let newest = partial.max(by: { $0.2 < $1.2 }) else {
            stopPolling()
            if let shownExample { activities.clear(kindOf: shownExample) }
            if let shownPartialName, let finished = DownloadScan.finishedName(for: shownPartialName, in: names) {
                activities.post(.downloaded(name: finished), duration: DownloadScan.doneDisplaySeconds)
            }
            shownExample = nil
            shownPartialName = nil
            return
        }
        shownPartialName = newest.0
        let url = directory.appendingPathComponent(newest.0)
        let fraction = url.pathExtension.lowercased() == "download" ? SafariDownload.fraction(of: url) : nil
        let activity = LiveActivity.download(name: DownloadScan.displayName(newest.0), bytes: newest.1, fraction: fraction)
        activities.post(activity)
        shownExample = activity
        startPolling()
    }

    /// Size and latest modification; Safari's `.download` items are folders, so sum their files.
    private static func sizeAndModification(of url: URL) -> (Int64, Date)? {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
        var modified = values.contentModificationDate ?? .distantPast
        guard values.isDirectory == true else { return (Int64(values.fileSize ?? 0), modified) }
        var total: Int64 = 0
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys))
        while let child = enumerator?.nextObject() as? URL {
            guard let childValues = try? child.resourceValues(forKeys: keys) else { continue }
            total += Int64(childValues.fileSize ?? 0)
            if let date = childValues.contentModificationDate, date > modified { modified = date }
        }
        return (total, modified)
    }

    private func startPolling() {
        guard pollTimer == nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            self?.scan()
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
