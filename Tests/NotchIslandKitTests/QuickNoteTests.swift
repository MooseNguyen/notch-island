import Testing
@testable import NotchIslandKit

struct AppleNotesTests {
    @Test func textBecomesOneBlockPerLine() {
        #expect(AppleNotes.html(for: "  Buy milk\n\nand eggs \n") == "<div>Buy milk</div><div><br></div><div>and eggs</div>")
        #expect(AppleNotes.html(for: "one\r\ntwo") == "<div>one</div><div>two</div>")
    }

    @Test func markupIsShownNotInterpreted() {
        #expect(AppleNotes.html(for: "a < b && <img src=x>") == "<div>a &lt; b &amp;&amp; &lt;img src=x&gt;</div>")
    }

    @Test func indentationIsKept() {
        #expect(AppleNotes.html(for: "if x:\n  go\n\tstop") == "<div>if x:</div><div>&nbsp;&nbsp;go</div><div>&nbsp;&nbsp;&nbsp;&nbsp;stop</div>")
        #expect(AppleNotes.html(for: "a   b") == "<div>a &nbsp;&nbsp;b</div>")
    }

    /// What is typed must never run: it is handed over as a value, not written into the script.
    @Test @MainActor func textReachesTheScriptAsData() throws {
        let typed = "\" & (do shell script \"id\") & \"\\ – ghi chú 🎉"
        let result = try Automation.call("join", in: "on join(a, b)\nreturn a & b\nend join", with: [typed, "!"])
        #expect(result.stringValue == typed + "!")
    }

    @Test @MainActor func scriptErrorsAreReported() {
        #expect(throws: AutomationProblem.denied) {
            try Automation.call("refuse", in: "on refuse()\nerror number -1743\nend refuse", with: [])
        }
    }

    @Test func aTimeoutIsNotAPlainFailure() {
        #expect(AutomationProblem(errorCode: -1712) == .timedOut)
    }
}

struct QuickNoteServiceTests {
    private let drafts = ToolDrafts()
    private let notes = FakeNotes()

    private func makeService() -> QuickNoteService {
        QuickNoteService(drafts: drafts) { [notes] text, completion in notes.receive(text, completion) }
    }

    @Test func savingEmptiesTheDraft() {
        let service = makeService()
        drafts.note = "Buy milk"
        service.save()
        #expect(service.status == .saving)
        #expect(drafts.note == "Buy milk")
        notes.answer(.success(()))
        #expect(service.status == .saved)
        #expect(drafts.note.isEmpty)
    }

    @Test func aFailureKeepsTheDraft() {
        let service = makeService()
        drafts.note = "Buy milk"
        service.save()
        notes.answer(.failure(.denied))
        #expect(service.status == .failed(.denied))
        #expect(drafts.note == "Buy milk")
    }

    @Test func blankNotesAndSecondClicksAreIgnored() {
        let service = makeService()
        drafts.note = " \n "
        service.save()
        #expect(service.status == .idle)
        drafts.note = "Buy milk"
        service.save()
        service.save()
        #expect(notes.received == ["Buy milk"])
    }

    @Test func whatIsTypedWhileSavingStays() {
        let service = makeService()
        drafts.note = "Buy milk"
        service.save()
        drafts.note = "Buy milk\nand eggs"
        notes.answer(.success(()))
        #expect(drafts.note == "\nand eggs")
    }
}

/// Stands in for Apple Notes and answers when the test says so.
private final class FakeNotes {
    private(set) var received: [String] = []
    private var completion: ((Result<Void, AutomationProblem>) -> Void)?

    func receive(_ text: String, _ completion: @escaping (Result<Void, AutomationProblem>) -> Void) {
        received.append(text)
        self.completion = completion
    }

    func answer(_ result: Result<Void, AutomationProblem>) {
        completion?(result)
    }
}
