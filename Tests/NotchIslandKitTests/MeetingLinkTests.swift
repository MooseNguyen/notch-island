import Testing
@testable import NotchIslandKit

struct MeetingLinkTests {
    @Test func prefersTheEventURLThenLocationThenNotes() {
        let zoom = "https://us02web.zoom.us/j/123456789?pwd=abc"
        let meet = "https://meet.google.com/abc-defg-hij"
        #expect(MeetingLink.find(url: url(zoom), location: meet, notes: nil) == url(zoom))
        #expect(MeetingLink.find(url: nil, location: "Room 4 · \(meet)", notes: zoom) == url(meet))
        #expect(MeetingLink.find(url: nil, location: "Room 4", notes: "Join here: \(zoom).") == url(zoom))
    }

    @Test func knowsTheCommonServices() {
        for link in [
            "https://zoom.us/j/1",
            "https://meet.google.com/abc-defg-hij",
            "https://teams.microsoft.com/l/meetup-join/19%3ameeting",
            "https://teams.live.com/meet/9381",
            "https://acme.webex.com/meet/jane",
        ] {
            #expect(MeetingLink.find(url: url(link), location: nil, notes: nil) == url(link))
        }
    }

    @Test func rejectsUnsafeOrUnknownLinks() {
        for link in [
            "http://zoom.us/j/1",
            "https://zoom.us.evil.example/j/1",
            "https://evilzoom.us/j/1",
            "https://zoom.us@evil.example/j/1",
            "https://example.com/meeting",
            "javascript:alert(1)",
        ] {
            #expect(MeetingLink.find(url: optionalURL(link), location: link, notes: link) == nil, "\(link)")
        }
    }

    @Test func skipsBadLinksToFindAGoodOne() {
        let notes = "Agenda: https://example.com/doc then https://meet.google.com/xyz-abcd-efg"
        #expect(MeetingLink.find(url: url("https://example.com"), location: nil, notes: notes) == url("https://meet.google.com/xyz-abcd-efg"))
    }

    @Test func noLinkMeansNoButton() {
        #expect(MeetingLink.find(url: nil, location: nil, notes: nil) == nil)
        #expect(MeetingLink.find(url: nil, location: "", notes: "Lunch") == nil)
    }
}
