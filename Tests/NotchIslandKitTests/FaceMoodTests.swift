import Testing
@testable import NotchIslandKit

struct FaceMoodTests {
    @Test func neutralByDefault() {
        #expect(FaceMood.resolve(isOpen: false, capturing: false, idleSeconds: 5) == .neutral)
    }

    @Test func happyWhileOpen() {
        #expect(FaceMood.resolve(isOpen: true, capturing: false, idleSeconds: 0) == .happy)
    }

    @Test func surprisedByACopyOrScreenshotEvenWhenOpen() {
        #expect(FaceMood.resolve(isOpen: true, capturing: true, idleSeconds: 0) == .surprised)
    }

    @Test func sleepyAfterAMinuteWithoutPointerMovement() {
        #expect(FaceMood.resolve(isOpen: false, capturing: false, idleSeconds: 59) == .neutral)
        #expect(FaceMood.resolve(isOpen: false, capturing: false, idleSeconds: 60) == .sleepy)
    }

    @Test func openNotchNeverSleeps() {
        #expect(FaceMood.resolve(isOpen: true, capturing: false, idleSeconds: 600) == .happy)
    }
}
