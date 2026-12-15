import CoreGraphics
import Testing
@testable import NotchIslandKit

struct ShortcutListTests {
    let id1 = "1F2E3D4C-5B6A-4798-8A9B-0C1D2E3F4A5B"
    let id2 = "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE"

    @Test func readsNamesAndIdentifiers() {
        let output = "Morning Routine (\(id1))\nResize (Images) (\(id2))\n"
        #expect(ShortcutList.items(from: output) == [
            ShortcutItem(id: id1, name: "Morning Routine"),
            ShortcutItem(id: id2, name: "Resize (Images)"),
        ])
    }

    @Test func skipsOddLinesAndDuplicates() {
        let output = "\n  \nNo identifier\nBad (not-a-uuid)\nA (\(id1))\nA again (\(id1))\n ( \(id2))\n"
        #expect(ShortcutList.items(from: output) == [ShortcutItem(id: id1, name: "A")])
    }

    @Test func noShortcuts() {
        #expect(ShortcutList.items(from: "").isEmpty)
    }

    @Test func identifiers() {
        #expect(ShortcutList.isIdentifier(id1))
        #expect(ShortcutList.isIdentifier(id1.lowercased()))
        #expect(!ShortcutList.isIdentifier("--help"))
        #expect(!ShortcutList.isIdentifier("Morning Routine"))
    }
}

struct ShortcutCommandTests {
    @Test func listAndRun() {
        let list = ShortcutsService.listCommand
        #expect(list.executable == "/usr/bin/shortcuts")
        #expect(list.arguments == ["list", "--show-identifiers"])
        #expect(ShortcutsService.runArguments(id: "1F2E3D4C-5B6A-4798-8A9B-0C1D2E3F4A5B") == ["run", "1F2E3D4C-5B6A-4798-8A9B-0C1D2E3F4A5B"])
        // Only identifiers are run, so nothing can be read as an option.
        #expect(ShortcutsService.runArguments(id: "--input-path") == nil)
    }
}

struct ShortcutPinTests {
    let a = ShortcutItem(id: "A", name: "Alpha")
    let b = ShortcutItem(id: "B", name: "Beta")

    @Test func pinUpToFourWithoutDuplicates() {
        var pins: [String] = []
        for id in ["A", "B", "A", "C", "D", "E"] { pins = ShortcutPins.pinning(id, to: pins) }
        #expect(pins == ["A", "B", "C", "D"])
        #expect(ShortcutPins.limit == 4)
    }

    @Test func unpin() {
        #expect(ShortcutPins.unpinning("B", from: ["A", "B", "C"]) == ["A", "C"])
    }

    @Test func deletedShortcutsDropOut() {
        #expect(ShortcutPins.pruned(["B", "X", "A"], available: [a, b]) == ["B", "A"])
        #expect(ShortcutPins.shown(["B", "X", "A"], available: [a, b]) == [b, a])
    }

    @Test func pinsAreSaved() {
        let defaults = freshDefaults()
        let settings = AppSettings(defaults: defaults)
        #expect(settings.pinnedShortcuts.isEmpty)
        settings.pinnedShortcuts = ["A", "B"]
        #expect(AppSettings(defaults: defaults).pinnedShortcuts == ["A", "B"])
    }

    @Test func toolsTabIsTallerForTheShortcutsRow() {
        #expect(NotchMetrics.contentSize(for: .tools, jsonExpanded: false, screenWidth: 1512) == CGSize(width: 860, height: 190))
    }

    @Test func runningLabel() {
        #expect(ShortcutPins.failureMessage(name: "Alpha") == "“Alpha” didn’t finish")
    }
}
