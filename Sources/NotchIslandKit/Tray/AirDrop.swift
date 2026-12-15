import AppKit

/// Where a drag over the open notch lands: the left half keeps files in the Tray, the right
/// half sends them with AirDrop.
enum DropZone: Equatable {
    case tray, airDrop

    static func zone(x: CGFloat, width: CGFloat) -> DropZone {
        guard width > 0 else { return .tray }
        return x < width / 2 ? .tray : .airDrop
    }
}

enum AirDrop {
    /// Local files that still exist; AirDrop can't send links or moved files.
    static func sendable(_ urls: [URL]) -> [URL] {
        urls.filter { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
    }
}

/// Opens the system AirDrop picker and shows a wing once the files are sent.
final class AirDropSender: NSObject, NSSharingServiceDelegate {
    private let activities: LiveActivityCenter
    static let sentDisplaySeconds: TimeInterval = 2.4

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
        // The notch panel never activates the app; the picker needs it in front.
        NSApp.activate()
        service.perform(withItems: files)
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        activities.post(.shared(count: items.count), duration: Self.sentDisplaySeconds)
    }
}
