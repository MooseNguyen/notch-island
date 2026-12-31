import Testing
@testable import NotchIslandKit

struct ClipboardRestoreTests {
    private func item(_ text: String, at seconds: Double, pinned: Bool = false) -> ClipboardItem {
        ClipboardItem(content: .text(text), date: date(seconds), pinned: pinned)
    }

    @Test func clearedItemsGoBackBelowWhatWasCopiedSince() {
        var history = ClipboardHistory(items: [item("pin", at: 0, pinned: true), item("c", at: 3), item("b", at: 2)])
        let removed = history.clearUnpinned()
        history.insert(item("new", at: 9))
        history.restore(removed)
        #expect(history.items.map(\.preview) == ["pin", "new", "c", "b"])
    }

    @Test func aPinnedItemGoesBackToItsPlace() {
        var history = ClipboardHistory(items: [item("1", at: 1, pinned: true), item("2", at: 2, pinned: true), item("3", at: 3, pinned: true)])
        let second = history.items[1]
        history.remove(id: second.id)
        history.restore([second], pinnedAt: 1)
        #expect(history.items.map(\.preview) == ["1", "2", "3"])
    }

    @Test func textCopiedAgainMeanwhileIsNotDoubled() {
        var history = ClipboardHistory(items: [item("same", at: 1)])
        let removed = history.clearUnpinned()
        history.insert(item("same", at: 5))
        history.restore(removed)
        #expect(history.items.map(\.date) == [date(5)])
    }

    @Test func theLimitStillHolds() {
        var history = ClipboardHistory(items: (0..<ClipboardHistory.capacity).reversed().map { item("\($0)", at: Double($0)) })
        let removed = history.clearUnpinned()
        history.insert(item("new", at: 99))
        #expect(history.restore(removed).map(\.preview) == ["0"])
        #expect(history.items.count == ClipboardHistory.capacity)
    }
}

@MainActor
struct ClipboardUndoTests {
    private let directory = makeTemporaryDirectory()

    private func makeService(undoSeconds: Double = 0.3) -> ClipboardService {
        let service = ClipboardService(activities: LiveActivityCenter(), settings: AppSettings(defaults: freshDefaults()),
                                       directory: directory, pasteboard: privatePasteboard(), undoSeconds: undoSeconds)
        service.start()
        return service
    }

    @Test func aRemovedImageKeepsItsFileUntilTheTimeIsUp() async throws {
        let file = pinImage(inClipboard: directory)
        let service = makeService()
        service.remove(service.items[0])
        #expect(service.items.isEmpty)
        #expect(service.undoableCount == 1)
        #expect(fileExists(file))
        #expect(try await eventually { !fileExists(file) })
        #expect(service.undoableCount == 0)
        service.undoRemoval()
        #expect(service.items.isEmpty)
    }

    @Test func undoBringsAnImageBackForGood() async throws {
        let file = pinImage(inClipboard: directory)
        let service = makeService(undoSeconds: 0.1)
        service.remove(service.items[0])
        service.undoRemoval()
        try await Task.sleep(for: .milliseconds(300))
        #expect(service.items.count == 1)
        #expect(fileExists(file))
    }

    @Test func secretsAreGoneAtOnce() {
        let service = makeService()
        service.copyRecognized("plain")
        service.copyRecognized("ghp_aBcDeFgHiJkLmNoPqRsTuVwXyZ0123456789")
        service.clearHistory()
        #expect(service.undoableCount == 1)
        service.undoRemoval()
        #expect(service.items.map(\.preview) == ["plain"])
    }

    @Test func onlyTheLatestRemovalCanBeUndone() {
        let service = makeService()
        for text in ["a", "b"] { service.copyRecognized(text) }
        service.remove(service.items[0])
        service.remove(service.items[0])
        service.undoRemoval()
        #expect(service.items.map(\.preview) == ["a"])
    }
}

struct TrayUndoTests {
    private let directory = makeTemporaryDirectory()

    @Test func filesGoBackToTheirPlaceAndAreSaved() {
        let store = TrayStore(storeDirectory: directory)
        store.add(["c", "b", "a"].map { makeFile(named: $0, in: directory) })
        store.remove(store.items[1])
        store.undoRemoval()
        #expect(store.items.map(\.name) == ["a", "b", "c"])
        store.clear()
        #expect(store.undoableCount == 3)
        store.add([makeFile(named: "new", in: directory), directory.appendingPathComponent("b")])
        store.undoRemoval()
        #expect(store.undoableCount == 0)
        #expect(store.items.map(\.name) == ["b", "new", "a", "c"])
        #expect(TrayStore(storeDirectory: directory).items.map(\.name) == ["b", "new", "a", "c"])
    }
}

struct TrayOrderTests {
    private let directory = makeTemporaryDirectory()

    private var savedNames: [String] { TrayStore(storeDirectory: directory).items.map(\.name) }

    private func fourFiles() -> TrayStore {
        let store = TrayStore(storeDirectory: directory)
        store.add(["d", "c", "b", "a"].map { makeFile(named: $0, in: directory) })
        return store
    }

    @Test func aFileTakesThePlaceOfAnotherInBothDirections() {
        let store = fourFiles()
        let files = store.items
        store.move(files[0].id, to: files[2].id)
        #expect(store.items.map(\.name) == ["b", "c", "a", "d"])
        store.move(files[3].id, to: files[1].id)
        #expect(store.items.map(\.name) == ["d", "b", "c", "a"])
    }

    @Test func theOrderIsSavedOnlyWhenKept() {
        let store = fourFiles()
        store.move(store.items[0].id, to: store.items[3].id)
        #expect(savedNames == ["a", "b", "c", "d"])
        store.keepOrder()
        #expect(savedNames == ["b", "c", "d", "a"])
    }

    @Test func aCancelledDragKeepsWhatChangedMeanwhile() {
        let store = fourFiles()
        let before = store.items
        store.move(before[0].id, to: before[3].id)
        store.add([makeFile(named: "new", in: directory)])
        store.remove(before[1])
        store.restoreOrder(before.map(\.id))
        #expect(store.items.map(\.name) == ["new", "a", "c", "d"])
    }
}

struct SearchMatchTests {
    @Test func aMatchNearTheStartKeepsTheStart() {
        #expect(SearchMatch.excerpt(of: "Hello world", query: "WORLD") == "Hello world")
        #expect(SearchMatch.excerpt(of: "Hello world", query: " ") == "Hello world")
    }

    @Test func aHiddenMatchIsBroughtIntoView() {
        let text = longText(5000) + " the needle is here"
        #expect(SearchMatch.excerpt(of: text, query: "Needle") == "…the needle is here")
        #expect(SearchMatch.excerpt(of: "one\ntwo\nthree\nfour needle", query: "needle") == "…four needle")
    }

    @Test func longTextIsCutShort() {
        #expect(SearchMatch.excerpt(of: longText(5000), query: "").count == SearchMatch.length)
    }

    @Test func everyMatchIsMarked() {
        let marked = SearchMatch.highlighted("Cat, cat and café", query: "cat")
        #expect(marked.runs.filter { $0.backgroundColor != nil }.count == 2)
        #expect(SearchMatch.highlighted("Cat", query: "").runs.allSatisfy { $0.backgroundColor == nil })
    }
}
