import Testing
@testable import NotchIslandKit

struct AirDropTests {
    @Test func leftHalfKeepsRightHalfSends() {
        #expect(DropZone.zone(x: 100, width: 800) == .tray)
        #expect(DropZone.zone(x: 399, width: 800) == .tray)
        #expect(DropZone.zone(x: 400, width: 800) == .airDrop)
        #expect(DropZone.zone(x: 790, width: 800) == .airDrop)
    }

    @Test func unknownWidthKeepsTheOldBehaviour() {
        #expect(DropZone.zone(x: 500, width: 0) == .tray)
    }

    @Test func onlyExistingFilesAreSent() {
        let folder = makeTemporaryDirectory()
        let file = makeFile(named: "photo.png", in: folder)
        let missing = folder.appendingPathComponent("gone.txt")
        #expect(AirDrop.sendable([file, missing, url("https://example.com/a.png")]) == [file])
        deleteFile(folder)
    }

    @Test func sentFilesShowAWing() {
        let sent = LiveActivity.shared(count: 2)
        #expect(sent.isWide)
        #expect(LiveActivityResolver.resolve([.download(name: "a", bytes: 1), sent]) == sent)
    }
}

struct TrayAirDropBoxTests {
    @Test func theTrayTabHasItsOwnAirDropBoxSoTheNotchDoesNotSplit() {
        #expect(DropZone.zone(x: 790, width: 800, tab: .tray) == .tray)
        #expect(DropZone.zone(x: 790, width: 800, tab: .island) == .airDrop)
        #expect(DropZone.zone(x: 100, width: 800, tab: .island) == .tray)
    }
}
