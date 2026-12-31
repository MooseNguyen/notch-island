import Foundation
import Observation
import os

struct TrayItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var path: String
    var bookmark: Data

    var url: URL { URL(fileURLWithPath: path) }
}

/// Files parked on the tray. Stores bookmarks so moved files are still found.
@Observable
final class TrayStore {
    private(set) var items: [TrayItem] = []
    /// How many files `undoRemoval` would bring back; 0 when it is too late.
    private(set) var undoableCount = 0
    /// The whole tray as it was before the last removal.
    @ObservationIgnored private lazy var undo = PendingUndo<[TrayItem]> { [weak self] _ in self?.undoableCount = 0 }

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
        remove { $0.id == item.id }
    }

    func clear() {
        remove { _ in true }
    }

    private func remove(where isRemoved: (TrayItem) -> Bool) {
        let before = items
        items.removeAll(where: isRemoved)
        guard items.count < before.count else { return }
        undo.hold(before)
        undoableCount = before.count - items.count
        save()
    }

    /// Moves a file to the place of another, which makes room. Not saved until `keepOrder`.
    func move(_ id: UUID, to target: UUID) {
        guard id != target, let from = items.firstIndex(where: { $0.id == id }),
              let to = items.firstIndex(where: { $0.id == target }) else { return }
        var moved = items
        moved.insert(moved.remove(at: from), at: to)
        items = moved
    }

    func keepOrder() {
        save()
    }

    /// Takes back moves that weren't kept. Files added since stay on top.
    func restoreOrder(_ ids: [UUID]) {
        guard items.map(\.id) != ids else { return }
        let added = items.filter { !ids.contains($0.id) }
        items = added + ids.compactMap { id in items.first { $0.id == id } }
    }

    /// Brings back what was removed last, if that was moments ago. Files added since stay on top.
    func undoRemoval() {
        guard let before = undo.take() else { return }
        undoableCount = 0
        var place = items.count
        for item in before.reversed() {
            if let index = items.firstIndex(where: { $0.id == item.id }) {
                place = index
            } else if !items.contains(where: { $0.path == item.path }) {
                items.insert(item, at: place)
            }
        }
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
