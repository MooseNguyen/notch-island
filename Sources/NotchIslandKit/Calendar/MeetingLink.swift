import Foundation

/// Finds a video-call link in a calendar event.
///
/// Invitations can come from anyone, so only https links to well-known meeting services are
/// accepted. That way a crafted invite can't make the Join button open an arbitrary page.
enum MeetingLink {
    /// Hosts allowed exactly, and domains whose subdomains are allowed too.
    private static let exactHosts: Set<String> = ["meet.google.com", "teams.microsoft.com", "teams.live.com"]
    private static let domains = ["zoom.us", "webex.com"]

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// The first meeting link in the event's URL, then its location, then its notes.
    static func find(url: URL?, location: String?, notes: String?) -> URL? {
        if let url, isMeeting(url) { return url }
        for text in [location, notes].compactMap({ $0 }) {
            if let link = links(in: text).first(where: isMeeting) { return link }
        }
        return nil
    }

    static func isMeeting(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil,
              let host = parts.host?.lowercased() else { return false }
        return exactHosts.contains(host) || domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func links(in text: String) -> [URL] {
        guard let detector else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range).compactMap(\.url)
    }
}
