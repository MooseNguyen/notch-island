import Testing
@testable import NotchIslandKit

struct SnippetLibraryTests {
    @Test func aBlankTitleFallsBackToTheFirstLine() {
        #expect(Snippet(title: "", text: "\n  git status \nmore").displayTitle == "git status")
        #expect(Snippet(title: "Undo", text: "git reset").displayTitle == "Undo")
        #expect(Snippet(title: "", text: longText(200)).displayTitle.count == Snippet.derivedTitleLimit + 1)
    }

    @Test func savingAddsOnTopAndReplacesInPlace() {
        var library = SnippetLibrary()
        library.save(Snippet(title: "a", text: "1"))
        library.save(Snippet(title: " b ", text: "2"))
        #expect(library.snippets.map(\.title) == ["b", "a"])
        var edited = library.snippets[1]
        edited.text = "3"
        library.save(edited)
        #expect(library.snippets.map(\.text) == ["2", "3"])
        let savedBlank = library.save(Snippet(title: "c", text: " \n"))
        #expect(!savedBlank)
        #expect(library.snippets.count == 2)
    }

    @Test func savingTheSameClipboardEntryTwiceAddsOne() {
        var library = SnippetLibrary()
        let folder = library.addFolder(named: "Git")
        library.add(text: "x", to: nil)
        library.add(text: "x", to: nil)
        #expect(library.snippets.count == 1)
        library.add(text: "x", to: folder?.id)
        #expect(library.snippets.count == 2)
    }

    @Test func folderNamesAreTrimmedAndUnique() {
        var library = SnippetLibrary()
        let git = library.addFolder(named: " Git ")
        let react = library.addFolder(named: "React")
        #expect(library.folders.map(\.name) == ["Git", "React"])
        let taken = library.addFolder(named: "git")
        let blank = library.addFolder(named: "  ")
        #expect(taken == nil && blank == nil)
        let recased = library.renameFolder(git!.id, to: "GIT")
        let clashed = library.renameFolder(react!.id, to: "git")
        #expect(recased && !clashed)
        #expect(library.folders.map(\.name) == ["GIT", "React"])
    }

    @Test func deletingAFolderKeepsItsSnippets() {
        var library = SnippetLibrary()
        let folder = library.addFolder(named: "Git")!
        library.save(Snippet(title: "a", text: "1", folderID: folder.id))
        library.removeFolder(folder.id)
        #expect(library.folders.isEmpty)
        #expect(library.snippets.map(\.folderID) == [nil])
        // A draft opened before the folder went still saves.
        library.save(Snippet(title: "b", text: "2", folderID: folder.id))
        #expect(library.snippets.map(\.folderID) == [nil, nil])
    }

    @Test func searchCoversTitleAndTextInsideTheFolder() {
        var library = SnippetLibrary()
        let folder = library.addFolder(named: "Git")!
        library.save(Snippet(title: "Undo", text: "git reset", folderID: folder.id))
        library.save(Snippet(title: "Reset form", text: "form.clear()"))
        #expect(library.snippets(in: nil, matching: " RESET ").count == 2)
        #expect(library.snippets(in: folder.id, matching: "reset").map(\.title) == ["Undo"])
        #expect(library.snippets(in: folder.id, matching: "form").isEmpty)
        #expect(library.count(in: folder.id) == 1)
        library.move(library.snippets[0].id, to: folder.id)
        #expect(library.count(in: folder.id) == 2)
    }
}

struct SnippetStoreTests {
    @Test func snippetsSurviveARestart() {
        let directory = makeTemporaryDirectory()
        defer { deleteFile(directory) }
        let store = SnippetStore(directory: directory)
        let folder = store.update { $0.addFolder(named: "Git") }
        store.update { $0.save(Snippet(title: "a", text: "1", folderID: folder?.id)) }
        let reopened = SnippetStore(directory: directory)
        #expect(reopened.library == store.library)
        #expect(reopened.library.snippets.count == 1)
        #expect(reopened.problem == nil)
    }

    @Test func anUnreadableFileIsSetAsideNotOverwritten() {
        let directory = makeTemporaryDirectory()
        defer { deleteFile(directory) }
        writeText("{ broken", to: directory.appendingPathComponent("snippets.json"))
        let store = SnippetStore(directory: directory)
        guard case .setAside(let name) = store.problem else {
            Issue.record("expected the file to be set aside")
            return
        }
        store.update { $0.save(Snippet(title: "a", text: "1")) }
        #expect(readText(directory.appendingPathComponent(name)) == "{ broken")
        #expect(SnippetStore(directory: directory).library.snippets.count == 1)
    }

    @Test func aFailedSaveIsReportedAndClearsOnceItWorks() {
        let directory = makeTemporaryDirectory()
        let store = SnippetStore(directory: directory)
        deleteFile(directory)
        store.update { $0.save(Snippet(title: "a", text: "1")) }
        #expect(store.problem == .notSaved)
        #expect(store.library.snippets.count == 1)
        makeFolder(named: directory.lastPathComponent, in: directory.deletingLastPathComponent())
        defer { deleteFile(directory) }
        store.update { $0.save(Snippet(title: "b", text: "2")) }
        #expect(store.problem == nil)
    }
}
