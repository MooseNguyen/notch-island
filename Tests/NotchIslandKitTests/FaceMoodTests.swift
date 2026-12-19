import Testing
@testable import NotchIslandKit

struct FaceMoodTests {
    @Test func neutralByDefault() {
        #expect(FaceMood.resolve(isOpen: false, activity: nil, idleSeconds: 5) == .neutral)
    }

    @Test func smilesOnlyForAMomentAfterOpening() {
        #expect(FaceMood.resolve(isOpen: true, activity: nil, idleSeconds: 0, reaction: .greeting) == .happy)
        #expect(FaceMood.resolve(isOpen: true, activity: nil, idleSeconds: 0) == .neutral)
    }

    @Test func answersWhatWasDoneUnlessSomethingWasCopied() {
        let charging = LiveActivity.power(charging: true, percent: 50)
        #expect(FaceMood.resolve(isOpen: true, activity: charging, idleSeconds: 0, reaction: .removed) == .refusing)
        #expect(FaceMood.resolve(isOpen: true, activity: charging, idleSeconds: 0, reaction: .greeting) == .charged)
        #expect(FaceMood.resolve(isOpen: true, activity: .capture(.text), idleSeconds: 0, reaction: .removed) == .charged)
    }

    @Test func aGlanceDoesNotCutAnAnswerShort() {
        let model = NotchViewModel()
        model.react(.greeting)
        model.react(.looking(1))
        #expect(model.reaction == .looking(1))
        model.react(.ate)
        model.react(.looking(-1))
        #expect(model.reaction == .ate)
        model.clearReaction()
        #expect(model.reaction == nil)
    }

    @Test func smilesAtACopyAndIsSurprisedByAScreenshotEvenWhenOpen() {
        #expect(FaceMood.resolve(isOpen: true, activity: .capture(.text), idleSeconds: 0) == .charged)
        #expect(FaceMood.resolve(isOpen: true, activity: .capture(.screenshot), idleSeconds: 0) == .surprised)
    }

    @Test func sleepyAfterAMinuteWithoutPointerMovement() {
        #expect(FaceMood.resolve(isOpen: false, activity: nil, idleSeconds: 59) == .neutral)
        #expect(FaceMood.resolve(isOpen: false, activity: nil, idleSeconds: 60) == .sleepy)
    }

    @Test func openNotchNeverSleeps() {
        #expect(FaceMood.resolve(isOpen: true, activity: nil, idleSeconds: 600) == .neutral)
    }
}
