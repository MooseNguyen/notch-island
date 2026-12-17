import Testing
@testable import NotchIslandKit

struct DevFoldersSettingTests {
    @Test func defaultsToDevInHome() {
        #expect(AppSettings(defaults: freshDefaults()).devFolders == [homePath() + "/Dev"])
    }

    @Test func theSingleFolderSavedBeforeBecomesTheFirst() {
        let defaults = freshDefaults()
        defaults.set("/Users/me/Work", forKey: "devFolder")
        #expect(AppSettings(defaults: defaults).devFolders == ["/Users/me/Work"])
    }

    @Test func foldersAreSaved() {
        let defaults = freshDefaults()
        AppSettings(defaults: defaults).devFolders = ["/a", "/b"]
        #expect(AppSettings(defaults: defaults).devFolders == ["/a", "/b"])
    }

    @Test func addingSkipsAFolderAlreadyThere() {
        #expect(DevFolders.adding("/b", to: ["/a"]) == ["/a", "/b"])
        #expect(DevFolders.adding("/a/", to: ["/a"]) == ["/a"])
    }

    @Test func theLastFolderCannotBeRemoved() {
        #expect(DevFolders.removing("/a", from: ["/a", "/b"]) == ["/b"])
        #expect(DevFolders.removing("/a", from: ["/a"]) == ["/a"])
    }
}

struct MultiFolderScanTests {
    @Test func newestReposAcrossAllFoldersUpToTheLimit() {
        let work = makeTemporaryDirectory()
        let home = makeTemporaryDirectory()
        for index in 0..<6 { makeRepo(named: "w\(index)", in: work, touchedSecondsAgo: Double(index * 2)) }
        for index in 0..<6 { makeRepo(named: "h\(index)", in: home, touchedSecondsAgo: Double(index * 2 + 1)) }
        let names = RepoScanner.repos(in: [work, home]).map(\.lastPathComponent)
        #expect(names == ["w0", "h0", "w1", "h1", "w2", "h2", "w3", "h3"])
        deleteFile(work)
        deleteFile(home)
    }

    @Test func missingFoldersAreSkipped() {
        let root = makeTemporaryDirectory()
        makeRepo(named: "app", in: root, touchedSecondsAgo: 10)
        #expect(RepoScanner.repos(in: [url("file:///no/such/folder"), root]).map(\.lastPathComponent) == ["app"])
        deleteFile(root)
    }

    @Test func aFolderListedTwiceCountsOnce() {
        let root = makeTemporaryDirectory()
        makeRepo(named: "app", in: root, touchedSecondsAgo: 10)
        #expect(RepoScanner.repos(in: [root, root]).count == 1)
        deleteFile(root)
    }
}

struct RepoLabelTests {
    @Test func plainNamesWhenTheyAreUnique() {
        let labels = RepoLabels.labels(for: [url("file:///Users/me/Dev/app"), url("file:///Users/me/Work/api")])
        #expect(labels[url("file:///Users/me/Dev/app")] == "app")
        #expect(labels[url("file:///Users/me/Work/api")] == "api")
    }

    @Test func theParentFolderTellsTwinsApart() {
        let labels = RepoLabels.labels(for: [url("file:///Users/me/Dev/api"), url("file:///Users/me/Work/api")])
        #expect(labels[url("file:///Users/me/Dev/api")] == "api · Dev")
        #expect(labels[url("file:///Users/me/Work/api")] == "api · Work")
    }
}
