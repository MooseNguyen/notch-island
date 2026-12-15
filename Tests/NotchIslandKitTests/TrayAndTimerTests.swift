import Testing
@testable import NotchIslandKit

struct PomodoroTests {
    @Test func startsIdle() {
        let pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        #expect(pomodoro.phase == .idle)
        #expect(pomodoro.remaining(now: date(0)) == 0)
    }

    @Test func focusThenRestThenIdle() {
        var pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        pomodoro.start(now: date(0))
        #expect(pomodoro.phase == .focus)
        #expect(pomodoro.remaining(now: date(60)) == 24 * 60)
        #expect(pomodoro.tick(now: date(25 * 60 - 1)) == nil)
        #expect(pomodoro.tick(now: date(25 * 60)) == .focusEnded)
        #expect(pomodoro.phase == .rest)
        #expect(pomodoro.completedFocusSessions == 1)
        #expect(pomodoro.remaining(now: date(25 * 60)) == 5 * 60)
        #expect(pomodoro.tick(now: date(30 * 60)) == .breakEnded)
        #expect(pomodoro.phase == .idle)
    }

    @Test func lateTickStillCountsBreakFromFocusEnd() {
        var pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        pomodoro.start(now: date(0))
        _ = pomodoro.tick(now: date(27 * 60))
        #expect(pomodoro.remaining(now: date(27 * 60)) == 3 * 60)
    }

    @Test func stopReturnsToIdle() {
        var pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        pomodoro.start(now: date(0))
        pomodoro.stop()
        #expect(pomodoro.phase == .idle)
        #expect(pomodoro.tick(now: date(9999)) == nil)
    }

    @Test func skipMovesToNextPhase() {
        var pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        pomodoro.start(now: date(0))
        pomodoro.skip(now: date(100))
        #expect(pomodoro.phase == .rest)
        #expect(pomodoro.remaining(now: date(100)) == 5 * 60)
        #expect(pomodoro.completedFocusSessions == 0)
    }
}

struct TrayStoreTests {
    @Test func addingSameFileTwiceKeepsOne() {
        let directory = makeTemporaryDirectory()
        let file = makeFile(named: "a.txt", in: directory)
        let store = TrayStore(storeDirectory: directory)
        store.add([file])
        store.add([file])
        #expect(store.items.count == 1)
        #expect(store.items.first?.name == "a.txt")
    }

    @Test func persistsAcrossInstances() {
        let directory = makeTemporaryDirectory()
        let file = makeFile(named: "b.pdf", in: directory)
        TrayStore(storeDirectory: directory).add([file])
        #expect(TrayStore(storeDirectory: directory).items.map(\.name) == ["b.pdf"])
    }

    @Test func missingFilesDroppedOnLoad() {
        let directory = makeTemporaryDirectory()
        let file = makeFile(named: "gone.txt", in: directory)
        TrayStore(storeDirectory: directory).add([file])
        deleteFile(file)
        #expect(TrayStore(storeDirectory: directory).items.isEmpty)
    }

    @Test func removeDeletesOnlyFromTray() {
        let directory = makeTemporaryDirectory()
        let file = makeFile(named: "keep.txt", in: directory)
        let store = TrayStore(storeDirectory: directory)
        store.add([file])
        store.remove(store.items[0])
        #expect(store.items.isEmpty)
        #expect(TrayStore(storeDirectory: directory).items.isEmpty)
    }
}
