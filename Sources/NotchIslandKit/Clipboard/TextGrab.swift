import SwiftUI

/// What a "Copy Text" button shows while and after reading an image.
enum TextGrabStatus: Equatable {
    case reading, copied, noText, failed

    static let displaySeconds: TimeInterval = 3

    init(_ result: TextRecognition) {
        switch result {
        case .text: self = .copied
        case .noText: self = .noText
        case .failed: self = .failed
        }
    }

    var message: String {
        switch self {
        case .reading: return "Reading…"
        case .copied: return "Text copied"
        case .noText: return "No text found"
        case .failed: return "Couldn't read this image"
        }
    }

    var color: Color {
        switch self {
        case .reading: return Theme.secondaryText
        case .copied: return .green
        case .noText, .failed: return .orange
        }
    }
}

enum TextGrab {
    /// Reads the image at `file`, copies its text through `clipboard` (so it joins the
    /// history), and reports progress; the final status clears itself after a few seconds.
    @MainActor
    static func copyText(from file: URL, into clipboard: ClipboardService, status: @escaping (TextGrabStatus?) -> Void) {
        status(.reading)
        Task { @MainActor in
            let result = await TextRecognizer.recognize(fileAt: file)
            if case .text(let text) = result { clipboard.copyRecognized(text) }
            let final = TextGrabStatus(result)
            status(final)
            try? await Task.sleep(for: .seconds(TextGrabStatus.displaySeconds))
            status(nil)
        }
    }
}
