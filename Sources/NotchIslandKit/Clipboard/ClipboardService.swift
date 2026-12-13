import AppKit
import os

/// Records clipboard history by polling the pasteboard's change count.
final class ClipboardService: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    /// When false, copies are not recorded (for example while handling sensitive data).
    @Published var isRecording = true

    static let pollInterval: TimeInterval = 0.6

    private let pasteboard = NSPasteboard.general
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

    init(activities: LiveActivityCenter, settings: AppSettings, directory: URL = SupportDirectory.folder("clipboard")) {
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
        guard let item = readItem() else { return }
        deleteFiles(of: history.insert(item))
        commit()
        if settings.captureAnimationsEnabled {
            let kind: CaptureKind = item.text == nil ? .image : .text
            activities.post(.capture(kind), duration: kind.displaySeconds)
        }
    }

    private func readItem() -> ClipboardItem? {
        // Copied files show up as their name; skip them so the history stays about content.
        if pasteboard.types?.contains(.fileURL) == true { return nil }
        if let text = pasteboard.string(forType: .string) {
            guard ClipboardHistory.accepts(text: text) else { return nil }
            return ClipboardItem(content: .text(text), date: Date(), sensitive: ClipboardClassifier.isSensitive(text))
        }
        guard let image = NSImage(pasteboard: pasteboard),
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
              png.count <= ClipboardHistory.maxImageBytes else { return nil }
        let fileName = UUID().uuidString + ".png"
        do {
            try png.write(to: imagesDirectory.appendingPathComponent(fileName), options: .atomic)
        } catch {
            log.error("Could not store clipboard image: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return ClipboardItem(content: .image(fileName: fileName), date: Date())
    }

    // MARK: - Persistence

    private func commit() {
        items = history.items
        savePinned()
    }

    /// Only pinned entries survive a restart; the rest of the history stays in memory.
    private func savePinned() {
        let pinned = history.items.filter(\.pinned)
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
            let pinned = try JSONDecoder().decode([ClipboardItem].self, from: data)
            history = ClipboardHistory(items: pinned)
            items = history.items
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
