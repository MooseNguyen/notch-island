import Testing
@testable import NotchIslandKit

struct AirDropSentTests {
    @Test func sendingShowsTheFilesPreview() {
        let activities = LiveActivityCenter()
        let sender = AirDropSender(activities: activities)
        let preview = makeImage()
        sender.shareSucceeded(count: 2, preview: preview)
        #expect(sender.sent?.preview === preview)
        #expect(sender.sent?.count == 2)
        #expect(activities.current == .shared(count: 2))
    }

    @Test func sentPreviewGoesAwayWithItsActivity() {
        let sender = AirDropSender(activities: LiveActivityCenter())
        sender.shareSucceeded(count: 1, preview: makeImage())
        let first = sender.sent
        sender.shareSucceeded(count: 3, preview: nil)
        // An older timer must not clear a newer "Sent".
        sender.clearSent(first)
        #expect(sender.sent?.count == 3)
        sender.clearSent(sender.sent)
        #expect(sender.sent == nil)
    }

    @Test func wingImagePerActivity() {
        let cover = makeImage()
        let sent = makeImage()
        #expect(ActivityArtwork.image(for: .shared(count: 1), nowPlaying: cover, sent: sent) === sent)
        #expect(ActivityArtwork.image(for: .nowPlaying(isPlaying: true), nowPlaying: cover, sent: sent) === cover)
        #expect(ActivityArtwork.image(for: .downloaded(name: "a.zip"), nowPlaying: cover, sent: sent) == nil)
    }

    @Test func sentCaptions() {
        #expect(AirDropBoxCaption.sent(count: 1) == "Sent")
        #expect(AirDropBoxCaption.sent(count: 3) == "Sent 3 files")
    }
}
