import Foundation

/// ~/Library/Application Support/NotchIsland and its subfolders.
enum SupportDirectory {
    static let root: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("NotchIsland", isDirectory: true)
    }()

    /// Returns `root/name`, creating it if needed.
    static func folder(_ name: String) -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
