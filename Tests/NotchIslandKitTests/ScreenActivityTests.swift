import Testing
@testable import NotchIslandKit

struct ScreenActivityTests {
    @Test func wakingWhileLockedStaysInactive() {
        let screen = ScreenActivity()
        #expect(screen.isActive)
        screen.handle(.locked)
        screen.handle(.slept)
        screen.handle(.woke)
        #expect(!screen.isActive)
        screen.handle(.unlocked)
        #expect(screen.isActive)
    }

    @Test func reportsOnlyChanges() {
        let screen = ScreenActivity()
        var reported: [Bool] = []
        screen.onChange { reported.append($0) }
        screen.handle(.slept)
        screen.handle(.locked)
        screen.handle(.woke)
        screen.handle(.unlocked)
        #expect(reported == [false, true])
    }
}
