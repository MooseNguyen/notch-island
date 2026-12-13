import Testing
@testable import NotchIslandKit

struct AutoCloseTests {
    @Test func hotkeyOpenDoesNotCloseBeforePointerVisits() {
        #expect(NotchInteraction.allowsHoverClose(enteredSinceOpen: false, isEditingText: false, mouseButtonDown: false) == false)
    }

    @Test func closesAfterPointerVisitedAndLeft() {
        #expect(NotchInteraction.allowsHoverClose(enteredSinceOpen: true, isEditingText: false, mouseButtonDown: false))
    }

    @Test func staysOpenWhileTyping() {
        #expect(NotchInteraction.allowsHoverClose(enteredSinceOpen: true, isEditingText: true, mouseButtonDown: false) == false)
    }

    @Test func staysOpenWhileDragging() {
        #expect(NotchInteraction.allowsHoverClose(enteredSinceOpen: true, isEditingText: false, mouseButtonDown: true) == false)
    }
}

struct OrphanImageTests {
    @Test func unreferencedImagesAreOrphans() {
        let pinned = [ClipboardItem(content: .image(fileName: "keep.png"), date: date(0), pinned: true)]
        let orphans = ClipboardHistory.orphanedImageFiles(onDisk: ["keep.png", "old.png", "older.png"], referencedBy: pinned)
        #expect(orphans.sorted() == ["old.png", "older.png"])
    }
}

struct CalendarRolloverTests {
    @Test func reloadsWhenDayChangesEvenWithoutEvents() {
        #expect(CalendarAgenda.needsReload(loadedDay: date(0), now: date(86_400 * 2), timeZoneIdentifier: "UTC"))
    }

    @Test func noReloadSameDay() {
        #expect(CalendarAgenda.needsReload(loadedDay: date(0), now: date(3_600), timeZoneIdentifier: "UTC") == false)
    }
}

struct StaleDownloadTests {
    @Test func recentlyModifiedIsActive() {
        #expect(DownloadScan.isActive(modified: date(100), now: date(130)))
    }

    @Test func untouchedForAMinuteIsStale() {
        #expect(DownloadScan.isActive(modified: date(0), now: date(61)) == false)
    }
}

struct JSONDeterminismTests {
    @Test func keysAreSorted() {
        #expect(JSONTool.format("{\"b\":1,\"a\":2}", mode: .minify) == .success("{\"a\":2,\"b\":1}"))
    }
}
