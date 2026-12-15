import Testing
@testable import NotchIslandKit

/// The adapter must not outlive NotchIsland, even when the app is killed or crashes.
@Suite(.serialized)
struct AdapterGuardTests {
    @Test func childStopsWhenTheAppGoesAway() throws {
        let run = try #require(startGuard())
        #expect(run.childIsAlive)
        // What the kernel does when the app dies: the write end of the guard's stdin closes.
        try run.stdin.fileHandleForWriting.close()
        #expect(run.exitStatus(within: 5) != nil)
        #expect(run.waitForChildToExit(within: 5))
    }

    @Test func childStopsWhenTheGuardIsTerminated() throws {
        let run = try #require(startGuard())
        run.process.terminate()
        #expect(run.exitStatus(within: 5) != nil)
        #expect(run.waitForChildToExit(within: 5))
    }

    @Test func guardExitsWithTheChild() throws {
        let run = try #require(startGuard(then: "exit 3"))
        #expect(run.exitStatus(within: 5) == 3)
    }

    @Test func streamArguments() {
        #expect(MediaRemoteSource.guardedArguments(guard: "/g.pl", command: ["/usr/bin/perl", "/a.pl", "/F", "stream"])
            == ["/g.pl", "/usr/bin/perl", "/a.pl", "/F", "stream"])
    }
}
