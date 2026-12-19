import CoreGraphics
import Testing
@testable import NotchIslandKit

struct DevCommandTests {
    let repo = url("file:///Users/me/Dev/my%20app;rm")

    @Test func gitNeverRunsRepoConfiguredCommandsOrPrompts() {
        for command in [GitCommand.status(repo: repo), GitCommand.lastCommit(repo: repo), GitCommand.pull(repo: repo)] {
            #expect(command.executable == "/usr/bin/git")
            #expect(Array(command.arguments.prefix(4)) == ["-c", "core.fsmonitor=false", "-C", "/Users/me/Dev/my app;rm"])
            #expect(environmentValue("GIT_TERMINAL_PROMPT", in: command) == "0")
        }
    }

    @Test func statusDoesNotTakeTheIndexLock() {
        #expect(environmentValue("GIT_OPTIONAL_LOCKS", in: GitCommand.status(repo: repo)) == "0")
        #expect(GitCommand.status(repo: repo).arguments.suffix(3) == ["status", "--porcelain=v2", "--branch"])
    }

    @Test func pullOnlyMovesForward() throws {
        let root = makeTemporaryDirectory()
        defer { deleteFile(root) }
        let origin = root.appendingPathComponent("origin"), clone = root.appendingPathComponent("clone")
        makeFolder(named: "origin", in: root)
        try runGit(["init", "--quiet", "--initial-branch=main"], in: origin)
        func status() -> RepoStatus? { CommandRunner.run(GitCommand.status(repo: clone)).flatMap(GitStatusParser.parse) }

        try commitFile("one", in: origin)
        try runGit(["clone", "--quiet", origin.path, clone.path], in: root)
        try commitFile("two", in: origin)
        #expect(CommandRunner.run(GitCommand.pull(repo: clone)) != nil)
        #expect(readText(clone.appendingPathComponent("file.txt")) == "two")

        // Both sides changed the same file: refused, also for someone whose pulls rebase.
        try runGit(["config", "pull.rebase", "true"], in: clone)
        try commitFile("theirs", in: origin)
        try commitFile("mine", in: clone)
        #expect(CommandRunner.run(GitCommand.pull(repo: clone)) == nil)
        #expect(readText(clone.appendingPathComponent("file.txt")) == "mine")
        #expect(status()?.hasDiverged == true)
        #expect(status()?.changedFiles == 0)
    }

    @Test func runsWithoutAShell() {
        let result = CommandRunner.run(Command(executable: "/bin/echo", arguments: ["$(whoami)", ";", "hi"], timeout: 5))
        #expect(result == "$(whoami) ; hi\n")
    }

    /// Many commands at once must not starve the threads that read their output.
    @Test func manyCommandsAtOnceAllReturnTheirOutput() {
        let results = runConcurrently(80) { index in
            CommandRunner.run(Command(executable: "/bin/echo", arguments: [String(index)], timeout: 10))
        }
        #expect(results.enumerated().allSatisfy { $0.element == String($0.offset) + "\n" })
    }

    @Test func timesOut() {
        #expect(CommandRunner.run(Command(executable: "/bin/sleep", arguments: ["5"], timeout: 0.3)) == nil)
    }

    @Test func failureOrMissingToolGivesNil() {
        #expect(CommandRunner.run(Command(executable: "/usr/bin/false", arguments: [], timeout: 5)) == nil)
        #expect(CommandRunner.run(Command(executable: "/no/such/tool", arguments: [], timeout: 5)) == nil)
    }
}

struct StopConfirmationTests {
    @Test func secondTapWithinTheWindowStops() {
        var confirm = StopConfirmation()
        #expect(confirm.tap("4821:3000", now: date(0)) == false)
        #expect(confirm.isArmed("4821:3000", now: date(1)))
        #expect(confirm.tap("4821:3000", now: date(2)) == true)
        #expect(!confirm.isArmed("4821:3000", now: date(2)))
    }

    @Test func expiresAfterThreeSeconds() {
        var confirm = StopConfirmation()
        _ = confirm.tap("a", now: date(0))
        #expect(!confirm.isArmed("a", now: date(StopConfirmation.window + 0.1)))
        #expect(confirm.tap("a", now: date(StopConfirmation.window + 0.1)) == false)
    }

    @Test func tappingAnotherRowRearms() {
        var confirm = StopConfirmation()
        _ = confirm.tap("a", now: date(0))
        #expect(confirm.tap("b", now: date(1)) == false)
        #expect(confirm.tap("a", now: date(1.5)) == false)
    }

    @Test func stopsOnlyIfThePortIsStillHeldByThatProcess() {
        let target = ListeningPort(pid: 4821, command: "node", port: 3000, isOwn: true)
        let reused = ListeningPort(pid: 4821, command: "python", port: 8000, isOwn: true)
        #expect(PortStopper.isStillListening(target, in: [target]))
        #expect(!PortStopper.isStillListening(target, in: [reused]))
        #expect(!PortStopper.isStillListening(target, in: []))
    }
}

struct NewTabTests {
    @Test func newTabsAppearOnceForExistingUsers() {
        let defaults = freshDefaults()
        defaults.set(["island", "timer"], forKey: "enabledTabs")
        let settings = AppSettings(defaults: defaults)
        #expect(settings.enabledTabs == [.island, .music, .dev, .agents, .timer])
        // Still there on the next launch, without the user touching the list.
        #expect(AppSettings(defaults: defaults).enabledTabs == [.island, .music, .dev, .agents, .timer])
        // Turned off later, it stays off.
        settings.enabledTabs = [.island, .timer]
        #expect(AppSettings(defaults: defaults).enabledTabs == [.island, .timer])
    }

    @Test func devFolderDefaultsToDevInHome() {
        let settings = AppSettings(defaults: freshDefaults())
        #expect(settings.devFolders == [homePath() + "/Dev"])
        #expect(settings.enabledTabs.contains(.dev))
    }
}

struct DevLayoutTests {
    @Test func devComesAfterTrayBeforeTimer() {
        #expect(DockTab.allCases == [.island, .clipboard, .tray, .music, .dev, .agents, .timer, .calendar, .tools])
    }

    @Test func devTabIsWideAndTall() {
        #expect(NotchMetrics.contentSize(for: .dev, jsonExpanded: false, screenWidth: 1728) == CGSize(width: 1000, height: 330))
    }

    @Test func portNumbersAreNeverGroupedByLocale() {
        let port = ListeningPort(pid: 31475, command: "Code Helper", port: 53685, isOwn: true)
        #expect(port.portLabel == ":53685")
        #expect(port.pidLabel == "31475")
    }
}
