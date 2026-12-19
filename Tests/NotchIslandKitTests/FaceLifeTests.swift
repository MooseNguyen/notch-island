import CoreGraphics
import Observation
import Testing
@testable import NotchIslandKit

@MainActor
struct FaceLifeTests {
    @Test func restsThenSleeps() {
        #expect(FaceRest(idleFor: 2.9) == .awake)
        #expect(FaceRest(idleFor: 3) == .resting)
        #expect(FaceRest(idleFor: 59.9) == .resting)
        #expect(FaceRest(idleFor: 60) == .asleep)
    }

    @Test func aPointerMoveWakesIt() {
        var now = 100.0
        let life = FaceLife(clock: { now })
        now += 60
        life.updateRest()
        #expect(life.rest == .asleep)
        #expect(life.ownLook != nil)
        life.pointerMoved()
        #expect(life.rest == .awake)
        #expect(life.glance == .zero)
        #expect(life.ownLook == nil)
    }

    @Test func countsFractionsOfASecond() {
        var now = 100.0
        let life = FaceLife(clock: { now })
        for _ in 0..<24 {
            now += 2.5
            life.updateRest()
        }
        #expect(life.rest == .asleep)
    }

    @Test func movingWhileAwakeChangesNothing() {
        let life = FaceLife(clock: { 100 })
        let changed = Flag()
        withObservationTracking {
            _ = life.rest
            _ = life.glance
        } onChange: { changed.isSet = true }
        life.pointerMoved()
        #expect(!changed.isSet)
    }

    /// SwiftUI may start the task again before the cancelled one has ended.
    @Test func hearsThePointerAfterARestart() async throws {
        var now = 100.0
        let life = FaceLife(clock: { now })
        let model = NotchViewModel()
        let first = Task { await life.run(following: model) }
        try await Task.sleep(for: .milliseconds(50))
        first.cancel()
        let second = Task { await life.run(following: model) }
        await first.value
        now += 60
        life.updateRest()
        #expect(life.rest == .asleep)
        model.trackPointer(.zero, time: 1)
        try await Task.sleep(for: .milliseconds(50))
        #expect(life.rest == .awake)
        second.cancel()
    }
}
