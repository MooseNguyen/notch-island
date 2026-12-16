import Foundation

/// What ⌃⌥V did, shown on the notch.
enum PlainTextNotice: Equatable {
    case converted, alreadyPlain, noText

    var message: String {
        switch self {
        case .converted: return "Plain text"
        case .alreadyPlain: return "Already plain"
        case .noText: return "No text"
        }
    }
}

/// Decides how to strip the formatting from what is on the clipboard.
enum PlainText {
    enum Decision: Equatable {
        case noText
        case alreadyPlain
        /// Put back only `text`, plus `markers` (empty types that ask clipboard apps not to
        /// record the copy), so a password stays hidden from them.
        case replace(text: String, markers: [String])
    }

    /// The ways apps write plain text; anything else on the clipboard carries formatting.
    static let plainTypes: Set<String> = [
        "public.utf8-plain-text",
        "public.utf16-plain-text",
        "public.utf16-external-plain-text",
        "public.plain-text",
        "NSStringPboardType",
    ]

    static let fileURLType = "public.file-url"

    static func decide(types: [String], string: String?) -> Decision {
        guard let string, !types.contains(fileURLType) else { return .noText }
        let markers = types.filter(ClipboardClassifier.ignoredTypes.contains)
        let formatted = types.contains { !plainTypes.contains($0) && !ClipboardClassifier.ignoredTypes.contains($0) }
        return formatted ? .replace(text: string, markers: markers) : .alreadyPlain
    }
}
