import AppKit
import Observation

/// Where a drag over the open notch lands: the left half keeps files in the Tray, the right
/// half sends them with AirDrop.
enum DropZone: Equatable {
    case tray, airDrop

    static func zone(x: CGFloat, width: CGFloat) -> DropZone {
        guard width > 0 else { return .tray }
        return x < width / 2 ? .tray : .airDrop
    }

    /// The Tray tab has its own AirDrop box, so there the whole notch keeps the files.
    static func zone(x: CGFloat, width: CGFloat, tab: DockTab) -> DropZone {
        tab == .tray ? .tray : zone(x: x, width: width)
    }
}

enum AirDropBoxCaption {
    static func text(names: [String], dragging: Bool, trayCount: Int) -> String {
        if dragging {
            switch names.count {
            case 0: return "Release to send"
            case 1: return names[0]
            default: return String(names.count) + " files"
            }
        }
        return trayCount == 0 ? "Drop files here" : "Drop files here, or click to send all"
    }

    static func sent(count: Int) -> String {
        count == 1 ? "Sent" : "Sent " + String(count) + " files"
    }
}

enum AirDrop {
    /// Local files that still exist; AirDrop can't send links or moved files.
    static func sendable(_ urls: [URL]) -> [URL] {
        urls.filter { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
    }
}

/// Opens the system AirDrop picker and shows a wing once the files are sent.
/// What was just sent, shown for a moment in the notch and in the Tray's AirDrop box.
struct SentAirDrop: Equatable {
    let id = UUID()
    let count: Int
    /// Thumbnail of the first file, or its icon.
    let preview: NSImage?

    static func == (lhs: SentAirDrop, rhs: SentAirDrop) -> Bool { lhs.id == rhs.id }
}

@Observable
final class AirDropSender: NSObject, NSSharingServiceDelegate {
    private(set) var sent: SentAirDrop?

    private let activities: LiveActivityCenter
    /// Preview of the first file being sent, made while the AirDrop picker is open.
    @ObservationIgnored private var pendingPreview: NSImage?
    @ObservationIgnored private var pendingFile: URL?
    static let sentDisplaySeconds: TimeInterval = 2.4
    static let previewSize = CGSize(width: 64, height: 64)

    init(activities: LiveActivityCenter) {
        self.activities = activities
    }

    func send(_ urls: [URL]) {
        let files = AirDrop.sendable(urls)
        guard !files.isEmpty, let service = NSSharingService(named: .sendViaAirDrop),
              service.canPerform(withItems: files) else {
            NSSound.beep()
            return
        }
        service.delegate = self
        preparePreview(of: files[0])
        // The notch panel never activates the app; the picker needs it in front.
        NSApp.activate()
        service.perform(withItems: files)
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        shareSucceeded(count: items.count, preview: pendingPreview)
    }

    func shareSucceeded(count: Int, preview: NSImage?) {
        let shown = SentAirDrop(count: count, preview: preview)
        sent = shown
        pendingPreview = nil
        pendingFile = nil
        activities.post(.shared(count: count), duration: Self.sentDisplaySeconds)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.sentDisplaySeconds) { [weak self] in
            self?.clearSent(shown)
        }
    }

    /// Clears `shown` unless something newer was sent since.
    func clearSent(_ shown: SentAirDrop?) {
        guard let shown, sent == shown else { return }
        sent = nil
    }

    private func preparePreview(of file: URL) {
        pendingFile = file
        pendingPreview = NSWorkspace.shared.icon(forFile: file.path)
        Task { @MainActor [weak self] in
            guard let thumbnail = await TrayPreview.thumbnail(for: file, size: Self.previewSize),
                  let self, self.pendingFile == file else { return }
            self.pendingPreview = thumbnail
        }
    }
}
