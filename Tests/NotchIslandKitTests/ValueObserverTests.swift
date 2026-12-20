import Observation
import Testing
@testable import NotchIslandKit

@MainActor
struct ValueObserverTests {
    @Observable
    final class Model {
        var value = 1
        var other = 1
    }

    @Test func reportsTheNewValue() async {
        let model = Model()
        var seen: [Int] = []
        let observer = ValueObserver({ model.value }) { seen.append($0) }
        await mainQueueTurn()
        #expect(seen.isEmpty)
        model.value = 2
        await mainQueueTurn()
        #expect(seen == [2])
        model.value = 3
        await mainQueueTurn()
        #expect(seen == [2, 3])
        withExtendedLifetime(observer) {}
    }

    @Test func changesMadeTogetherAreReportedOnce() async {
        let model = Model()
        var seen: [Int] = []
        let observer = ValueObserver({ model.value }) { seen.append($0) }
        model.value = 2
        model.value = 3
        await mainQueueTurn()
        #expect(seen == [3])
        withExtendedLifetime(observer) {}
    }

    @Test func anUnchangedResultIsNotReported() async {
        let model = Model()
        var seen: [Int] = []
        let observer = ValueObserver({ model.value }) { seen.append($0) }
        model.other = 2
        await mainQueueTurn()
        model.value = 5
        model.value = 1
        await mainQueueTurn()
        #expect(seen.isEmpty)
        withExtendedLifetime(observer) {}
    }

    @Test func aChangeMadeWhileReportingIsReportedToo() async {
        let model = Model()
        var seen: [Int] = []
        let observer = ValueObserver({ model.value }) {
            seen.append($0)
            if $0 == 2 { model.value = 3 }
        }
        model.value = 2
        await mainQueueTurn()
        await mainQueueTurn()
        #expect(seen == [2, 3])
        withExtendedLifetime(observer) {}
    }

    @Test func stopsWhenReleased() async {
        let model = Model()
        var seen: [Int] = []
        var observer: ValueObserver<Int>? = ValueObserver({ model.value }) { seen.append($0) }
        _ = observer
        model.value = 2
        observer = nil
        await mainQueueTurn()
        model.value = 3
        await mainQueueTurn()
        #expect(seen.isEmpty)
    }
}
