import Testing
@testable import NotchIslandKit

private let terminal = TerminalHost(name: "Terminal", appPath: "/Terminal.app")

private func job(_ pid: Int32, _ title: String = "npm test", seconds: Int = 0, host: TerminalHost? = terminal) -> TerminalJob {
    TerminalJob(pid: pid, title: title, seconds: seconds, host: host)
}

struct CommandWatchTests {
    @Test func onlyLongCommandsAreTold() {
        var watch = CommandWatch()
        #expect(watch.follow([job(1, seconds: 5), job(2, seconds: 5)], now: date(5)) == [1, 2])
        #expect(watch.finished(1, now: date(29)) == nil)
        #expect(watch.finished(2, now: date(30)) == FinishedCommand(program: "npm", duration: 30, host: terminal))
        // Told once.
        #expect(watch.finished(2, now: date(31)) == nil)
    }

    @Test func aCommandKeepsItsStartWhileItIsFollowed() {
        var watch = CommandWatch()
        _ = watch.follow([job(1, seconds: 10)], now: date(10))
        #expect(watch.follow([job(1, seconds: 20), job(3)], now: date(20)) == [3])
        // Suspended with Ctrl-Z: gone from the list, still there.
        #expect(watch.follow([], now: date(30)).isEmpty)
        #expect(watch.finished(1, now: date(100))?.duration == 100)
    }

    @Test func aCommandOutsideAnyAppIsLeftOut() {
        var watch = CommandWatch()
        #expect(watch.follow([job(1, seconds: 99, host: nil)], now: date(0)).isEmpty)
    }

    @Test func argumentsAreNeverShown() {
        #expect(job(1, "curl -H token:secret").program == "curl")
        #expect(job(1, "./bin/server --key=secret").program == "server")
        #expect(job(1, "").program == "")
    }

    @Test func findsTheAppOfACommand() {
        #expect(terminal.matches(bundlePath: "/Terminal.app", bundleID: "x"))
        #expect(!terminal.matches(bundlePath: nil, bundleID: "x"))
        let iTerm = TerminalHost(name: "iTerm", appPath: nil)
        #expect(iTerm.matches(bundlePath: "/Applications/iTerm.app", bundleID: "com.googlecode.iterm2"))
        #expect(!iTerm.matches(bundlePath: nil, bundleID: nil))
    }

    @Test func durationsAreShort() {
        #expect([30, 130.9, 3599, 7509].map { WingFormat.duration($0) } == ["0:30", "2:10", "59:59", "2h 5m"])
    }

    @Test func claudeAndCIComeFirst() {
        let done = LiveActivity.commandDone(program: "npm", duration: 60)
        #expect(LiveActivityResolver.resolve([done, .agentsDone(count: 1)]) == .agentsDone(count: 1))
        #expect(LiveActivityResolver.resolve([.nowPlaying(isPlaying: true), done]) == done)
        #expect(FaceMood.resolve(isOpen: false, activity: done) == .wink)
    }
}

struct ForegroundProcessesTests {
    @Test func agreesWithPS() throws {
        let sleeper = try startSleeper()
        defer { sleeper.terminate() }
        let leaders = ForegroundProcesses.leaders(olderThan: 0)
        // A child of the tests has no terminal foreground of its own.
        #expect(!leaders.contains(sleeper.processIdentifier))
        // Every command `ps` lists is among them, unless it ended in between.
        let missing = (TerminalJobs.read() ?? []).map(\.pid).filter { !leaders.contains($0) }
        #expect(missing.isEmpty)
        #expect(ForegroundProcesses.leaders(olderThan: .infinity).isEmpty)
    }
}

@MainActor
struct CommandWatchServiceTests {
    private let settings = AppSettings(defaults: freshDefaults())
    private let activities = LiveActivityCenter()
    private let screen = ScreenActivity()

    /// Runs `body` with the service following two real processes, 40 s old as far as it knows.
    private func following(outOfSight: Bool = true, _ body: (_ end: (Int) -> Void) async throws -> Void) async throws {
        let sleepers = [try startSleeper(), try startSleeper()]
        defer { sleepers.forEach { $0.terminate() } }
        let jobs = sleepers.map { job($0.processIdentifier, seconds: 40) }
        let service = CommandWatchService(
            settings: settings, activities: activities, screen: screen,
            foreground: { Set(jobs.map(\.pid)) }, readJobs: { jobs }, isOutOfSight: { _ in outOfSight }
        )
        service.start()
        try await Task.sleep(for: .milliseconds(200))
        try await body { sleepers[$0].terminate() }
        withExtendedLifetime(service) {}
    }

    @Test func tellsTheEndAndCountsSeveral() async throws {
        try await following { end in
            #expect(activities.current == nil)
            end(0)
            try await wait { activities.current != nil }
            guard case .commandDone("npm", let duration, 1) = activities.current else {
                Issue.record("\(String(describing: activities.current))")
                return
            }
            #expect(duration >= 40 && duration < 60)
            end(1)
            try await wait {
                if case .commandDone(_, _, 2) = activities.current { return true }
                return false
            }
        }
    }

    @Test func saysNothingWhenTheTerminalIsInFront() async throws {
        try await following(outOfSight: false) { end in
            end(0)
            try await Task.sleep(for: .milliseconds(300))
            #expect(activities.current == nil)
        }
    }

    @Test func saysNothingWhileLocked() async throws {
        try await following { end in
            screen.handle(.locked)
            end(0)
            try await Task.sleep(for: .milliseconds(300))
            #expect(activities.current == nil)
            // What is still running is followed through the lock.
            screen.handle(.unlocked)
            end(1)
            try await wait { activities.current != nil }
        }
    }

    @Test func switchingItOffStopsIt() async throws {
        try await following { end in
            settings.commandAlerts = false
            try await Task.sleep(for: .milliseconds(100))
            end(0)
            try await Task.sleep(for: .milliseconds(300))
            #expect(activities.current == nil)
        }
    }

    @Test func readsCommandLinesOnlyForSomethingNew() async throws {
        var reads = 0
        let service = CommandWatchService(
            settings: settings, activities: activities, screen: screen,
            foreground: { [1] }, readJobs: { reads += 1; return reads == 1 ? nil : [] }, isOutOfSight: { _ in true }
        )
        service.start()
        // Each unlock looks again. The first read failed, so it is tried once more, then no longer.
        for _ in 0..<3 {
            try await Task.sleep(for: .milliseconds(100))
            screen.handle(.locked)
            screen.handle(.unlocked)
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(reads == 2)
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<60 where !condition() {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(condition())
    }
}
