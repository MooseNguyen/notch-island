import AppKit
import os

/// Records clipboard history by polling the pasteboard's change count.
final class ClipboardService: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    /// When false, copies are not recorded (for example while handling sensitive data).
    @Published var isRecording = true

    static let pollInterval: TimeInterval = 0.6

    private let pasteboard: NSPasteboard
    private let activities: LiveActivityCenter
    private let settings: AppSettings
    private let directory: URL
    private let imagesDirectory: URL
    private var history = ClipboardHistory()
    private var lastChangeCount: Int
    private var timer: Timer?
    private let imageCache = NSCache<NSString, NSImage>()
    private let log = Logger(subsystem: "dev.notchisland.app", category: "clipboard")

    private var pinnedFile: URL { directory.appendingPathComponent("pinned.json") }

    init(activities: LiveActivityCenter, settings: AppSettings, directory: URL = SupportDirectory.folder("clipboard"),
         pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
        self.activities = activities
        self.settings = settings
        self.directory = directory
        imagesDirectory = directory.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        lastChangeCount = pasteboard.changeCount
        imageCache.countLimit = 40
    }

    func start() {
        loadPinned()
        deleteOrphanedImages()
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer?.tolerance = 0.2
    }

    deinit { timer?.invalidate() }

    // MARK: - Actions

    /// Puts an entry back on the clipboard without recording it again.
    func copy(_ item: ClipboardItem) {
        pasteboard.clearContents()
        switch item.content {
        case .text(let text):
            pasteboard.setString(text, forType: .string)
        case .image:
            guard let image = image(for: item) else { return }
            pasteboard.writeObjects([image])
        }
        lastChangeCount = pasteboard.changeCount
    }

    func copy(text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        lastChangeCount = pasteboard.changeCount
    }

    /// Copies a snippet. It isn't recorded in the history, but the notch shows the copy.
    func copySnippet(_ snippet: Snippet) {
        copy(text: snippet.text)
        showCapture(.text)
    }

    /// ⌃⌥V: keeps only the plain text of what is on the clipboard, so pasting it drops fonts,
    /// colours and links. A secret keeps its "don't record" markers. The copy isn't recorded
    /// again, and the notch says what happened.
    @discardableResult
    func stripFormatting() -> PlainTextNotice {
        let types = (pasteboard.types ?? []).map(\.rawValue)
        let notice: PlainTextNotice
        switch PlainText.decide(types: types, string: pasteboard.string(forType: .string)) {
        case .noText:
            notice = .noText
        case .alreadyPlain:
            notice = .alreadyPlain
        case .replace(let text, let markers):
            pasteboard.clearContents()
            for marker in markers { pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType(marker)) }
            pasteboard.setString(text, forType: .string)
            lastChangeCount = pasteboard.changeCount
            notice = .converted
        }
        activities.post(.capture(.plainText(notice)), duration: CaptureKind.plainText(notice).displaySeconds)
        return notice
    }

    /// Copies text read from an image and records it like any other copy: it shows up at the
    /// top of the history (secrets masked), unless recording is paused.
    func copyRecognized(_ text: String) {
        copy(text: text)
        guard isRecording, let item = Self.item(forText: text) else { return }
        record(item)
    }

    /// The file behind a stored image entry.
    func imageFile(for item: ClipboardItem) -> URL? {
        guard case .image(let fileName) = item.content else { return nil }
        return imagesDirectory.appendingPathComponent(fileName)
    }

    func togglePin(_ item: ClipboardItem) {
        history.togglePin(id: item.id)
        commit()
    }

    func remove(_ item: ClipboardItem) {
        if let removed = history.remove(id: item.id) { deleteFiles(of: [removed]) }
        commit()
    }

    /// Removes everything except pinned items.
    func clearHistory() {
        deleteFiles(of: history.clearUnpinned())
        commit()
    }

    func image(for item: ClipboardItem) -> NSImage? {
        guard case .image(let fileName) = item.content else { return nil }
        if let cached = imageCache.object(forKey: fileName as NSString) { return cached }
        guard let image = NSImage(contentsOf: imagesDirectory.appendingPathComponent(fileName)) else { return nil }
        imageCache.setObject(image, forKey: fileName as NSString)
        return image
    }

    // MARK: - Polling

    private func tick() {
        let expired = history.expire(now: Date())
        if !expired.isEmpty {
            deleteFiles(of: expired)
            commit()
        }
        let changeCount = pasteboard.changeCount
        guard changeCount != lastChangeCount else { return }
        lastChangeCount = changeCount
        // Paused: skip this copy for good, so resuming doesn't record it late.
        guard isRecording else { return }
        guard !ClipboardClassifier.shouldIgnore(types: pasteboard.types?.map(\.rawValue) ?? []) else { return }
        switch readCopy() {
        case .none:
            break
        case .item(let item):
            record(item)
        case .image(let data):
            storeImage(data, copiedAt: Date())
        }
    }

    private enum Copy {
        case item(ClipboardItem)
        /// Raw image data still to be encoded.
        case image(Data)
    }

    private func readCopy() -> Copy? {
        // Copied files show up as their name; skip them so the history stays about content.
        if pasteboard.types?.contains(.fileURL) == true { return nil }
        if let text = pasteboard.string(forType: .string) {
            return Self.item(forText: text).map(Copy.item)
        }
        guard let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) else { return nil }
        return .image(data)
    }

    private static func item(forText text: String) -> ClipboardItem? {
        guard ClipboardHistory.accepts(text: text) else { return nil }
        return ClipboardItem(content: .text(text), date: Date(), sensitive: ClipboardClassifier.isSensitive(text))
    }

    /// Encodes and saves a copied image in the background, then adds it to the history.
    private func storeImage(_ data: Data, copiedAt date: Date) {
        let file = imagesDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let log = log
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let png = ClipboardImage.encodePNG(data, maxBytes: ClipboardHistory.maxImageBytes) else { return }
            do {
                try png.write(to: file, options: .atomic)
            } catch {
                log.error("Could not store clipboard image: \(error.localizedDescription, privacy: .public)")
                return
            }
            DispatchQueue.main.async {
                self?.record(ClipboardItem(content: .image(fileName: file.lastPathComponent), date: date))
            }
        }
    }

    private func record(_ item: ClipboardItem) {
        deleteFiles(of: history.insert(item))
        commit()
        showCapture(item.text == nil ? .image : .text)
    }

    private func showCapture(_ kind: CaptureKind) {
        guard settings.captureAnimationsEnabled else { return }
        activities.post(.capture(kind), duration: kind.displaySeconds)
    }

    // MARK: - Persistence

    private func commit() {
        items = history.items
        savePinned()
    }

    /// Only pinned, non-sensitive entries survive a restart; the rest stays in memory.
    private func savePinned() {
        let pinned = ClipboardHistory.persistable(history.items)
        do {
            let data = try JSONEncoder().encode(pinned)
            try data.write(to: pinnedFile, options: [.atomic, .completeFileProtection])
        } catch {
            log.error("Could not save pinned clipboard items: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func loadPinned() {
        guard let data = try? Data(contentsOf: pinnedFile) else { return }
        do {
            let stored = try JSONDecoder().decode([ClipboardItem].self, from: data)
            // Older versions saved pinned secrets too; drop them and rewrite the file.
            let pinned = ClipboardHistory.persistable(stored)
            history = ClipboardHistory(items: pinned)
            items = history.items
            if pinned.count != stored.count { savePinned() }
        } catch {
            log.error("Ignoring unreadable pinned clipboard file: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Images of unpinned entries from a previous run are no longer reachable; remove them.
    private func deleteOrphanedImages() {
        let onDisk = (try? FileManager.default.contentsOfDirectory(atPath: imagesDirectory.path)) ?? []
        for fileName in ClipboardHistory.orphanedImageFiles(onDisk: onDisk, referencedBy: history.items) {
            try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(fileName))
        }
    }

    private func deleteFiles(of removed: [ClipboardItem]) {
        for item in removed {
            guard case .image(let fileName) = item.content else { continue }
            imageCache.removeObject(forKey: fileName as NSString)
            try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(fileName))
        }
    }
}
