import Foundation

struct ClipboardItem: Identifiable, Codable, Equatable {
    enum Content: Codable, Equatable {
        case text(String)
        /// File name of a PNG stored in the clipboard images directory.
        case image(fileName: String)
    }

    var id = UUID()
    var content: Content
    var date: Date
    var pinned = false
    var sensitive = false

    var preview: String {
        switch content {
        case .text(let text): return text
        case .image: return "Image"
        }
    }

    /// VoiceOver text: secrets are never read out, and long text is cut short.
    static let accessibilityLimit = 200

    var accessibilityText: String {
        if sensitive { return "Sensitive item" }
        let preview = preview
        guard preview.count > Self.accessibilityLimit else { return preview }
        return preview.prefix(Self.accessibilityLimit) + "…"
    }

    var text: String? {
        if case .text(let text) = content { return text }
        return nil
    }
}

/// Ordered history with deduplication, a size cap and expiry of secrets. Pinned items come
/// first, in the order they were pinned; the rest follows, newest first.
struct ClipboardHistory {
    static let capacity = 40
    static let sensitiveLifetime: TimeInterval = 60
    static let maxTextBytes = 200_000
    static let maxImageBytes = 8 * 1024 * 1024

    private(set) var items: [ClipboardItem] = []

    init(items: [ClipboardItem] = []) {
        self.items = items
    }

    /// Stored image files that no surviving item points to (left over from a previous run).
    static func orphanedImageFiles(onDisk fileNames: [String], referencedBy items: [ClipboardItem]) -> [String] {
        let referenced = Set(items.compactMap { item -> String? in
            if case .image(let fileName) = item.content { return fileName }
            return nil
        })
        return fileNames.filter { !referenced.contains($0) }
    }

    /// The items written to disk: pinned ones, never secrets. A pinned secret lasts until quit.
    static func persistable(_ items: [ClipboardItem]) -> [ClipboardItem] {
        items.filter { $0.pinned && !$0.sensitive }
    }

    /// Items matching `query` (case-insensitive). Secrets and images never match a search.
    static func filter(_ items: [ClipboardItem], query: String) -> [ClipboardItem] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return items }
        return items.filter { item in
            guard !item.sensitive, let text = item.text else { return false }
            return text.localizedCaseInsensitiveContains(query)
        }
    }

    static func accepts(text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && text.utf8.count <= maxTextBytes
    }

    private var pinnedCount: Int {
        items.firstIndex { !$0.pinned } ?? items.count
    }

    /// Adds `item` at the top of the history (a pinned one after the other pinned items).
    /// Copying the same text again moves it up, or leaves it in place when it is pinned.
    /// Returns the items that were dropped, so their stored files can be deleted.
    @discardableResult
    mutating func insert(_ item: ClipboardItem) -> [ClipboardItem] {
        var item = item
        if let text = item.text, let existing = items.firstIndex(where: { $0.text == text }) {
            item.id = items[existing].id
            if items[existing].pinned {
                item.pinned = true
                items[existing] = item
                return []
            }
            items.remove(at: existing)
        }
        items.insert(item, at: pinnedCount)
        return trim()
    }

    private mutating func trim() -> [ClipboardItem] {
        var dropped: [ClipboardItem] = []
        while items.count > Self.capacity, let lastUnpinned = items.lastIndex(where: { !$0.pinned }) {
            dropped.append(items.remove(at: lastUnpinned))
        }
        return dropped
    }

    /// When the next unpinned secret has to go; nil without one.
    var nextExpiry: Date? {
        items.filter { $0.sensitive && !$0.pinned }.map(\.date).min()?.addingTimeInterval(Self.sensitiveLifetime)
    }

    /// Removes unpinned secrets that have had their time and returns them.
    @discardableResult
    mutating func expire(now: Date) -> [ClipboardItem] {
        let expired = items.filter { $0.sensitive && !$0.pinned && now.timeIntervalSince($0.date) >= Self.sensitiveLifetime }
        items.removeAll { item in expired.contains { $0.id == item.id } }
        return expired
    }

    /// Removes every unpinned item and returns them, so their stored files can be deleted.
    @discardableResult
    mutating func clearUnpinned() -> [ClipboardItem] {
        let removed = items.filter { !$0.pinned }
        items.removeAll { !$0.pinned }
        return removed
    }

    /// Pinning moves an item to the end of the pinned ones; unpinning puts it back in the
    /// history by the date it was last copied.
    mutating func togglePin(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items.remove(at: index)
        item.pinned.toggle()
        if item.pinned {
            items.insert(item, at: pinnedCount)
        } else {
            insertByDate(item)
        }
    }

    private mutating func insertByDate(_ item: ClipboardItem) {
        let after = items[pinnedCount...].firstIndex { $0.date < item.date } ?? items.count
        items.insert(item, at: after)
    }

    /// Puts removed items back: a pinned one at `pinnedAt`, the rest by the date they were last
    /// copied. Text that was copied again meanwhile stays where it is now. Returns the items
    /// that no longer fit, so their stored files can be deleted.
    @discardableResult
    mutating func restore(_ removed: [ClipboardItem], pinnedAt: Int? = nil) -> [ClipboardItem] {
        for item in removed where item.text == nil || !items.contains(where: { $0.text == item.text }) {
            if item.pinned {
                items.insert(item, at: min(pinnedAt ?? pinnedCount, pinnedCount))
            } else {
                insertByDate(item)
            }
        }
        return trim()
    }

    @discardableResult
    mutating func remove(id: UUID) -> ClipboardItem? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        return items.remove(at: index)
    }
}
