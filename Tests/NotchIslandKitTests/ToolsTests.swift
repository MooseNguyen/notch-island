import Testing
@testable import NotchIslandKit

struct JSONToolTests {
    @Test func invalidReportsError() {
        guard case .failure(let error) = JSONTool.format("{\"a\": }", mode: .pretty) else {
            Issue.record("Expected a failure")
            return
        }
        #expect(error.message.hasPrefix("Invalid JSON"))
    }

    @Test func emptyInputAsksForJSON() {
        #expect(JSONTool.format("   ", mode: .minify) == .failure(JSONToolError(message: "Paste some JSON first.")))
    }

    @Test func keepsSlashesUnescaped() {
        #expect(JSONTool.format("{\"u\":\"a/b\"}", mode: .minify) == .success("{\"u\":\"a/b\"}"))
    }
}

struct QuickNoteStoreTests {
    @Test func entryFormat() {
        let entry = QuickNoteStore.entry(for: "  Buy milk \n", at: date(0), timeZoneIdentifier: "UTC")
        #expect(entry == "- [2001-01-01 00:00] Buy milk\n")
    }

    @Test func multilineNotesAreIndented() {
        let entry = QuickNoteStore.entry(for: "line one\nline two", at: date(0), timeZoneIdentifier: "UTC")
        #expect(entry == "- [2001-01-01 00:00] line one\n  line two\n")
    }

    @Test func appendsToFile() throws {
        let store = QuickNoteStore(directory: makeTemporaryDirectory())
        try store.append("first", at: date(0))
        try store.append("second", at: date(60))
        let contents = try #require(store.contents())
        #expect(contents.components(separatedBy: "\n").filter { !$0.isEmpty }.count == 2)
    }

    @Test func blankNoteRejected() {
        let store = QuickNoteStore(directory: makeTemporaryDirectory())
        #expect(throws: QuickNoteStore.NoteError.empty) { try store.append("  \n ", at: date(0)) }
    }
}

struct ColorHexTests {
    @Test func formatsComponents() {
        #expect(ColorHex.string(red: 1, green: 0.5, blue: 0) == "#FF8000")
        #expect(ColorHex.string(red: -1, green: 2, blue: 0.2) == "#00FF33")
    }
}
