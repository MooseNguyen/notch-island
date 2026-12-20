import AppKit
import Observation
import os

/// Records clipboard history by polling the pasteboard's change count. The poll rests while
/// the screens sleep or are locked; secrets have their own timer, so they still expire then.
@Observable
final class ClipboardService {
    private(set) var items: [ClipboardItem] = []
    /// When false, copies are not recorded (for example while handling sensitive data).
    var isRecording = true
    /// How many entries `undoRemoval` would bring back; 0 when it is too late.
    private(set) var undoableCount = 0

    static let pollInterval: TimeInterval = 0.6
    /// Enough for a card (60 points high) on a Retina display.
    private static let thumbnailPixels = 320

    private let pasteboard: NSPasteboard
    private let activities: LiveActivityCenter
    private let settings: AppSettings
    private let screen: ScreenActivity
    private let directory: URL
    private let now: () -> Date
    private let imagesDirectory: URL
    @ObservationIgnored private var history = ClipboardHistory()
    @ObservationIgnored private var lastChangeCount: Int
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var expiryTimer: Timer?
    /// The pinned entries in `pinnedFile`; nil until it is read or written.
    @ObservationIgnored private var savedPins: [ClipboardItem]?
    /// Entries just removed; their image files are kept until this is final.
    @ObservationIgnored private lazy var undo = PendingUndo<(items: [ClipboardItem], pinnedAt: Int?)>(seconds: undoSeconds) { [weak self] removed in
        self?.deleteFiles(of: removed.items)
        self?.undoableCount = 0
    }
    private let undoSeconds: TimeInterval
    private let thumbnails = NSCache<NSString, CGImage>()
    private let log = Logger(subsystem: "dev.notchisland.app", category: "clipboard")

    private var pinnedFile: URL { directory.appendingPathComponent("pinned.json") }

    init(activities: LiveActivityCenter, settings: AppSettings, screen: ScreenActivity = ScreenActivity(),
         directory: URL = SupportDirectory.folder("clipboard"), pasteboard: NSPasteboard = .general, now: @escaping () -> Date = Date.init,
         undoSeconds: TimeInterval = PendingUndoTime.seconds) {
        self.undoSeconds = undoSeconds
        self.pasteboard = pasteboard
        self.activities = activities
        self.settings = settings
        self.screen = screen
        self.directory = directory
        self.now = now
        imagesDirectory = directory.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        lastChangeCount = pasteboard.changeCount
        thumbnails.countLimit = ClipboardHistory.capacity
    }

    func start() {
        loadPinned()
        deleteOrphanedImages()
        setPolling(screen.isActive)
        screen.onChange { [weak self] isActive in self?.setPolling(isActive) }
        screen.onWake { [weak self] in self?.catchUpWithExpiry() }
    }

    deinit {
        pollTimer?.invalidate()
        expiryTimer?.invalidate()
    }

    // MARK: - Actions

    /// Puts an entry back on the clipboard without recording it again.
    func copy(_ item: ClipboardItem) {
        pasteboard.clearContents()
        switch item.content {
        case .text(let text):
            pasteboard.setString(text, forType: .string)
        case .image:
            guard let file = imageFile(for: item), let image = NSImage(contentsOf: file) else { return }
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
        guard let index = history.items.firstIndex(where: { $0.id == item.id }), let removed = history.remove(id: item.id) else { return }
        offerUndo([removed], pinnedAt: index)
        commit()
    }

    /// Removes everything except pinned items.
    func clearHistory() {
        offerUndo(history.clearUnpinned())
        commit()
    }

    /// Brings back what was removed last, if that was moments ago.
    func undoRemoval() {
        guard let removed = undo.take() else { return }
        undoableCount = 0
        deleteFiles(of: history.restore(removed.items, pinnedAt: removed.pinnedAt))
        commit()
    }

    /// Secrets aren't kept for an undo: they are gone at once.
    private func offerUndo(_ removed: [ClipboardItem], pinnedAt: Int? = nil) {
        undo.finish()
        let kept = removed.filter { !$0.sensitive }
        guard !kept.isEmpty else { return }
        undo.hold((kept, pinnedAt))
        undoableCount = kept.count
    }

    /// The small copy of an image entry shown on its card; `imageFile(for:)` has the original.
    func thumbnail(for item: ClipboardItem) -> CGImage? {
        guard let file = imageFile(for: item) else { return nil }
        let key = file.lastPathComponent as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }
        guard let thumbnail = ClipboardImage.thumbnail(of: file, maxPixels: Self.thumbnailPixels) else { return nil }
        thumbnails.setObject(thumbnail, forKey: key)
        return thumbnail
    }

    // MARK: - Polling

    var isPolling: Bool { pollTimer != nil }

    /// Starting looks once right away, for what was copied meanwhile.
    private func setPolling(_ active: Bool) {
        pollTimer?.invalidate()
        pollTimer = nil
        guard active else { return }
        // Nothing is read while a secret that has had its time is still there.
        expireSecrets()
        readPasteboard()
        let timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            self?.readPasteboard()
        }
        timer.tolerance = 0.2
        pollTimer = timer
    }

    private func readPasteboard() {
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

    /// Encodes and saves a copied image in the background, then adds it to the history. Its
    /// thumbnail is made there too, so opening the Clipboard tab doesn't wait for it.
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
            let thumbnail = ClipboardImage.thumbnail(of: file, maxPixels: Self.thumbnailPixels)
            DispatchQueue.main.async {
                if let thumbnail { self?.thumbnails.setObject(thumbnail, forKey: file.lastPathComponent as NSString) }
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

    // MARK: - Secrets

    /// When the next secret goes; nil without one.
    var secretExpiry: Date? { expiryTimer?.fireDate }

    private func expireSecrets() {
        let expired = history.expire(now: now())
        guard !expired.isEmpty else { return }
        deleteFiles(of: expired)
        commit()
    }

    /// Timers stand still while the Mac sleeps, so the time left is worked out again on wake.
    private func catchUpWithExpiry() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        expireSecrets()
        scheduleExpiry()
    }

    private func scheduleExpiry() {
        let next = history.nextExpiry
        guard next != secretExpiry else { return }
        expiryTimer?.invalidate()
        expiryTimer = nil
        guard let next else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.expiryTimer = nil
            self.expireSecrets()
            // Still there when the clock was set back meanwhile: wait for the new time.
            self.scheduleExpiry()
        }
        // Also while a menu is open or something is being dragged.
        RunLoop.main.add(timer, forMode: .common)
        expiryTimer = timer
    }

    // MARK: - Persistence

    private func commit() {
        items = history.items
        scheduleExpiry()
        savePinned()
    }

    /// Only pinned, non-sensitive entries survive a restart; the rest stays in memory.
    private func savePinned() {
        let pinned = ClipboardHistory.persistable(history.items)
        guard pinned != savedPins else { return }
        do {
            let data = try JSONEncoder().encode(pinned)
            try data.write(to: pinnedFile, options: [.atomic, .completeFileProtection])
            savedPins = pinned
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
            savedPins = stored
            savePinned()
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
            thumbnails.removeObject(forKey: fileName as NSString)
            try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(fileName))
        }
    }
}
