import Testing
@testable import NotchIslandKit

struct FaceMoodTests {
    @Test func neutralByDefault() {
        #expect(FaceMood.resolve(isOpen: false, activity: nil) == .neutral)
    }

    @Test func smilesOnlyForAMomentAfterOpening() {
        #expect(FaceMood.resolve(isOpen: true, activity: nil, reaction: .greeting) == .happy)
        #expect(FaceMood.resolve(isOpen: true, activity: nil) == .neutral)
    }

    @Test func answersWhatWasDoneUnlessSomethingWasCopied() {
        let charging = LiveActivity.power(charging: true, percent: 50)
        #expect(FaceMood.resolve(isOpen: true, activity: charging, reaction: .removed) == .refusing)
        #expect(FaceMood.resolve(isOpen: true, activity: charging, reaction: .greeting) == .charged)
        #expect(FaceMood.resolve(isOpen: true, activity: .capture(.text), reaction: .removed) == .charged)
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
        #expect(FaceMood.resolve(isOpen: true, activity: .capture(.text)) == .charged)
        #expect(FaceMood.resolve(isOpen: true, activity: .capture(.screenshot)) == .surprised)
    }

    @Test func sleepyAfterAMinuteWithoutPointerMovement() {
        #expect(FaceMood.resolve(isOpen: false, activity: nil, rest: .asleep) == .sleepy)
    }

    @Test func openNotchNeverSleeps() {
        #expect(FaceMood.resolve(isOpen: true, activity: nil, rest: .asleep) == .neutral)
    }
}
