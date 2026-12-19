import AppKit
import Testing
@testable import NotchIslandKit

private func event(_ code: Int, down: Bool = true, repeating: Bool = false, _ modifiers: NSEvent.ModifierFlags = []) -> MediaKeyEvent? {
    MediaKeyEvent(subtype: 8, data1: (code << 16) | ((down ? 0xA : 0xB) << 8) | (repeating ? 1 : 0), modifiers: modifiers)
}

struct MediaKeyEventTests {
    @Test func decodesKeyStateAndRepeat() throws {
        let press = try #require(event(0, repeating: true))
        #expect(press.key == .volumeUp && press.isDown && press.isRepeat)
        let release = try #require(event(3, down: false))
        #expect(release.key == .brightnessDown && !release.isDown && !release.isRepeat)
    }

    @Test func ignoresOtherKeysAndEvents() {
        #expect(event(16) == nil) // play/pause
        #expect(MediaKeyEvent(subtype: 7, data1: 0xA00, modifiers: []) == nil)
        #expect(MediaKeyEvent(subtype: 8, data1: 0, modifiers: []) == nil)
    }

    @Test func systemCombinationsStayWithMacOS() {
        #expect(event(0)?.belongsToSystem == false)
        #expect(event(0, [.shift, .option])?.belongsToSystem == false)
        #expect(event(0, .option)?.belongsToSystem == true)
        #expect(event(2, .control)?.belongsToSystem == true)
        #expect(event(2, .command)?.belongsToSystem == true)
    }
}

struct MediaKeyFilterTests {
    @Test func swallowsAHandledPressWithItsRelease() throws {
        var filter = MediaKeyFilter()
        #expect(filter.swallows(try #require(event(0))) { _ in true })
        #expect(filter.swallows(try #require(event(0, repeating: true))) { _ in true })
        #expect(filter.swallows(try #require(event(0, down: false))) { _ in true })
        // Only one release belongs to that press.
        #expect(!filter.swallows(try #require(event(0, down: false))) { _ in true })
    }

    @Test func returnsAnUnhandledPressWithItsRelease() throws {
        var filter = MediaKeyFilter()
        #expect(!filter.swallows(try #require(event(1))) { _ in false })
        #expect(!filter.swallows(try #require(event(1, down: false))) { _ in true })
    }

    @Test func releaseFollowsItsPressEvenIfModifiersChanged() throws {
        var filter = MediaKeyFilter()
        #expect(filter.swallows(try #require(event(0))) { _ in true })
        #expect(filter.swallows(try #require(event(0, down: false, .command))) { _ in true })
    }

    @Test func neverAsksToHandleASystemCombination() throws {
        var filter = MediaKeyFilter()
        var asked = false
        #expect(!filter.swallows(try #require(event(0, .option))) { _ in asked = true; return true })
        #expect(!asked)
    }
}

struct LevelStepTests {
    @Test func movesOneSixteenth() {
        #expect(LevelStep.next(from: 0.5, up: true, fine: false) == 0.5625)
        #expect(LevelStep.next(from: 0.5, up: false, fine: false) == 0.4375)
    }

    @Test func fineMovesAQuarterStep() {
        #expect(LevelStep.next(from: 0.5, up: true, fine: true) == 0.515625)
    }

    @Test func snapsToTheNextStop() {
        #expect(LevelStep.next(from: 0.52, up: true, fine: false) == 0.5625)
        #expect(LevelStep.next(from: 0.52, up: false, fine: false) == 0.5)
    }

    @Test func deviceRoundingDoesNotRepeatAStop() {
        #expect(LevelStep.next(from: 0.4999, up: true, fine: false) == 0.5625)
        #expect(LevelStep.next(from: 0.5001, up: false, fine: false) == 0.4375)
    }

    @Test func staysInRange() {
        #expect(LevelStep.next(from: 1, up: true, fine: false) == 1)
        #expect(LevelStep.next(from: 0.02, up: false, fine: false) == 0)
        #expect(LevelStep.next(from: 0, up: false, fine: true) == 0)
    }
}

struct PermissionPollingTests {
    @Test func slowsDownAfterAMinute() {
        #expect(PermissionPolling.interval(waitedFor: 0) == 2)
        #expect(PermissionPolling.interval(waitedFor: 59) == 2)
        #expect(PermissionPolling.interval(waitedFor: 60) == 30)
        #expect(PermissionPolling.interval(waitedFor: 3600) == 30)
    }
}
