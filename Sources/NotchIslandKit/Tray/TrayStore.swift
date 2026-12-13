import Foundation
import os

struct TrayItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var path: String
    var bookmark: Data

    var url: URL { URL(fileURLWithPath: path) }
}

/// Files parked on the tray. Stores bookmarks so moved files are still found.
final class TrayStore: ObservableObject {
    @Published private(set) var items: [TrayItem] = []

    private let file: URL
    private let log = Logger(subsystem: "dev.notchisland.app", category: "tray")

    init(storeDirectory: URL = SupportDirectory.folder("tray")) {
        file = storeDirectory.appendingPathComponent("tray.json")
        load()
    }

    func add(_ urls: [URL]) {
        var changed = false
        for url in urls where url.isFileURL {
            let path = url.standardizedFileURL.path
            guard !items.contains(where: { $0.path == path }) else { continue }
            let bookmark: Data
            do {
                bookmark = try url.bookmarkData()
            } catch {
                log.error("Could not add a file to the tray: \(error.localizedDescription, privacy: .public)")
                continue
            }
            items.insert(TrayItem(name: url.lastPathComponent, path: path, bookmark: bookmark), at: 0)
            changed = true
        }
        if changed { save() }
    }

    func remove(_ item: TrayItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: file) else { return }
        let stored: [TrayItem]
        do {
            stored = try JSONDecoder().decode([TrayItem].self, from: data)
        } catch {
            log.error("Ignoring unreadable tray file: \(error.localizedDescription, privacy: .public)")
            return
        }
        items = stored.compactMap(Self.resolve)
        if items.count != stored.count { save() }
    }

    /// Follows the bookmark to the file's current location; nil if it is gone.
    private static func resolve(_ item: TrayItem) -> TrayItem? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: item.bookmark, bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        var resolved = item
        resolved.path = url.standardizedFileURL.path
        resolved.name = url.lastPathComponent
        if stale, let fresh = try? url.bookmarkData() { resolved.bookmark = fresh }
        return resolved
    }

    private func save() {
        do {
            try JSONEncoder().encode(items).write(to: file, options: .atomic)
        } catch {
            log.error("Could not save tray: \(error.localizedDescription, privacy: .public)")
        }
    }
}
