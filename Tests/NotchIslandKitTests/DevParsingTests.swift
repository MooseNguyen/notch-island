import Testing
@testable import NotchIslandKit

struct LsofParserTests {
    let output = """
    p619
    crapportd
    u501
    f11
    n*:58217
    f12
    n*:58217
    p4821
    cnode
    u501
    f20
    n127.0.0.1:3000
    f21
    n[::1]:3000
    f22
    n*:9229
    p88
    cmDNSResponder
    u65
    f5
    n*:5353
    """

    @Test func onePortPerProcessAndPortSortedByPort() {
        let ports = LsofParser.parse(output, currentUser: 501)
        #expect(ports.map(\.port) == [3000, 5353, 9229, 58217])
        #expect(ports.first == ListeningPort(pid: 4821, command: "node", port: 3000, isOwn: true))
    }

    @Test func onlyOwnProcessesCanBeStopped() {
        let ports = LsofParser.parse(output, currentUser: 501)
        #expect(ports.first { $0.port == 5353 }?.isOwn == false)
        #expect(ports.first { $0.port == 58217 }?.isOwn == true)
    }

    @Test func emptyOrGarbageOutput() {
        #expect(LsofParser.parse("", currentUser: 501).isEmpty)
        #expect(LsofParser.parse("nonsense\nn*:abc\n", currentUser: 501).isEmpty)
    }
}

struct GitStatusParserTests {
    @Test func branchUpstreamAndChanges() {
        let output = """
        # branch.oid 53e50ba19a9500ba8ab780b8c4de90b289416550
        # branch.head main
        # branch.upstream origin/main
        # branch.ab +2 -3
        1 .M N... 100644 100644 100644 abc abc README.md
        2 R. N... 100644 100644 100644 abc abc R100 new.swift\told.swift
        ? notes.txt
        ! build/
        """
        let status = GitStatusParser.parse(output)
        #expect(status == RepoStatus(branch: "main", hasUpstream: true, ahead: 2, behind: 3, changedFiles: 3))
    }

    @Test func conflictsMatterMoreThanCommitsToPull() {
        func state(_ lines: String) -> RepoStatus.BranchState? { GitStatusParser.parse("# branch.head main\n" + lines)?.branchState }
        let behind = "# branch.upstream origin/main\n# branch.ab +0 -3\n"
        let conflict = "u UU N... 100644 100644 100644 100644 a1 b2 c3 app.swift\n"
        #expect(state(behind + conflict) == .conflicted)
        #expect(state(behind) == .behind)
        // Commits to push and changed files are fine.
        #expect(state("# branch.upstream origin/main\n# branch.ab +2 -0\n? notes.txt\n") == .upToDate)
        #expect(state("") == .upToDate)
    }

    @Test func detachedHeadWithoutUpstream() {
        let output = """
        # branch.oid 53e50ba19a9500ba8ab780b8c4de90b289416550
        # branch.head (detached)
        """
        #expect(GitStatusParser.parse(output) == RepoStatus(branch: nil, hasUpstream: false, ahead: 0, behind: 0, changedFiles: 0))
    }

    @Test func notGitOutput() {
        #expect(GitStatusParser.parse("") == nil)
    }

    @Test func lastCommitLine() {
        let commit = GitStatusParser.parseLastCommit("1765800000\u{0}Fix mouse-wheel tab switching\n")
        #expect(commit?.subject == "Fix mouse-wheel tab switching")
        #expect(commit?.date == unixDate(1_765_800_000))
        #expect(GitStatusParser.parseLastCommit("") == nil)
    }
}

struct RepoScannerTests {
    @Test func newestReposFirstSkippingNonReposAndHidden() {
        let root = makeTemporaryDirectory()
        makeRepo(named: "old", in: root, touchedSecondsAgo: 5000)
        makeRepo(named: "new", in: root, touchedSecondsAgo: 10)
        makeRepo(named: ".hidden", in: root, touchedSecondsAgo: 1)
        makeFolder(named: "not-a-repo", in: root)
        makeFile(named: "file.txt", in: root)
        #expect(RepoScanner.repos(in: root).map(\.lastPathComponent) == ["new", "old"])
        deleteFile(root)
    }

    @Test func capsTheList() {
        let root = makeTemporaryDirectory()
        for index in 0..<12 { makeRepo(named: "repo\(index)", in: root, touchedSecondsAgo: Double(index)) }
        #expect(RepoScanner.repos(in: root).count == RepoScanner.limit)
        deleteFile(root)
    }

    @Test func missingFolderHasNoRepos() {
        #expect(RepoScanner.repos(in: url("file:///no/such/folder")).isEmpty)
    }
}
