import Testing
@testable import NotchIslandKit

struct FaceMoodTests {
    @Test func neutralByDefault() {
        #expect(FaceMood.resolve(isOpen: false, activity: nil, idleSeconds: 5) == .neutral)
    }

    @Test func happyWhileOpen() {
        #expect(FaceMood.resolve(isOpen: true, activity: nil, idleSeconds: 0) == .happy)
    }

    @Test func surprisedByACopyOrScreenshotEvenWhenOpen() {
        #expect(FaceMood.resolve(isOpen: true, activity: .capture(.text), idleSeconds: 0) == .surprised)
    }

    @Test func sleepyAfterAMinuteWithoutPointerMovement() {
        #expect(FaceMood.resolve(isOpen: false, activity: nil, idleSeconds: 59) == .neutral)
        #expect(FaceMood.resolve(isOpen: false, activity: nil, idleSeconds: 60) == .sleepy)
    }

    @Test func openNotchNeverSleeps() {
        #expect(FaceMood.resolve(isOpen: true, activity: nil, idleSeconds: 600) == .happy)
    }
}
