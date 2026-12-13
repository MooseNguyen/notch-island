import Foundation

/// Text conversions offered on clipboard entries.
enum TextTransform: String, CaseIterable, Identifiable {
    case prettyJSON, minifyJSON, urlEncode, urlDecode, base64Encode, base64Decode

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prettyJSON: return "Pretty JSON"
        case .minifyJSON: return "Minify JSON"
        case .urlEncode: return "URL Encode"
        case .urlDecode: return "URL Decode"
        case .base64Encode: return "Base64 Encode"
        case .base64Decode: return "Base64 Decode"
        }
    }

    /// RFC 3986 unreserved characters.
    private static let urlAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// The converted text, or nil when the input isn't valid for this conversion.
    func apply(_ text: String) -> String? {
        switch self {
        case .prettyJSON: return try? JSONTool.format(text, mode: .pretty).get()
        case .minifyJSON: return try? JSONTool.format(text, mode: .minify).get()
        case .urlEncode: return text.addingPercentEncoding(withAllowedCharacters: Self.urlAllowed)
        case .urlDecode: return text.removingPercentEncoding
        case .base64Encode: return Data(text.utf8).base64EncodedString()
        case .base64Decode:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = Data(base64Encoded: trimmed) else { return nil }
            return String(data: data, encoding: .utf8)
        }
    }
}
