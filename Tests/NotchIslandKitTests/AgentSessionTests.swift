import Testing
@testable import NotchIslandKit

private func live(_ id: String, pid: Int32 = 1, status: String? = "idle", at milliseconds: Double = 0) -> LiveSessionRecord {
    LiveSessionRecord(pid: pid, sessionId: "cli-" + id, hostSessionId: "local_" + id, cwd: "/Users/me/Dev/app", name: id, status: status, statusUpdatedAt: milliseconds)
}

private func chat(_ id: String, at milliseconds: Double = 0, archived: Bool? = false) -> StoredChatRecord {
    StoredChatRecord(sessionId: "local_" + id, title: id, cwd: "/Users/me/Dev/app", lastActivityAt: milliseconds, isArchived: archived)
}

struct AgentSessionParsingTests {
    @Test func readsABusySession() {
        let json = #"{"pid":42,"sessionId":"c3","hostSessionId":"local_62f3-ab","cwd":"/Users/me/Dev/app/.claude/worktrees/fix-1","name":"Fix it","status":"busy","statusUpdatedAt":5000,"somethingNew":[1]}"#
        let session = LiveSessionRecord.parse(utf8(json))?.session
        #expect(session == AgentSession(id: "local_62f3-ab", title: "Fix it", project: "app", state: .running, since: unixDate(5), link: url("claude://code/continue?session=local_62f3-ab")))
    }

    @Test func missingFieldsStillGiveARow() {
        let session = LiveSessionRecord.parse(utf8(#"{"pid":42,"sessionId":"c3","cwd":"/Users/me/Dev/app"}"#))?.session
        #expect(session?.title == "app")
        #expect(session?.isRunning == false)
        #expect(session?.link == nil)
    }

    @Test func unusableFilesAreSkipped() {
        #expect(LiveSessionRecord.parse(garbageData()) == nil)
        #expect(LiveSessionRecord.parse(utf8(#"{"sessionId":"c3"}"#)) == nil)
        #expect(LiveSessionRecord.parse(utf8(#"{"pid":0,"sessionId":"c3"}"#)) == nil)
        #expect(StoredChatRecord.parse(utf8("{}")) == nil)
    }

    @Test func onlyTheAppsOwnIdsBecomeLinks() {
        #expect(ClaudeLink.chat("local_../new?q=hi") == nil)
        #expect(ClaudeLink.chat("new") == nil)
        #expect(ClaudeLink.chat("local_a\n") == nil)
    }
}

struct AgentListTests {
    @Test func runningComesFirstLongestOnTop() {
        let sessions = AgentLists.live([live("old-idle", at: 1), live("late", status: "busy", at: 9), live("idle", at: 5), live("early", status: "busy", at: 3)])
        #expect(sessions.map(\.title) == ["early", "late", "idle", "old-idle"])
    }

    @Test func waitingComesBeforeRunningLongestOnTop() {
        let sessions = AgentLists.live([live("busy", status: "busy", at: 1), live("new", status: "waiting", at: 9), live("idle", at: 10), live("old", status: "waiting", at: 5)])
        #expect(sessions.map(\.title) == ["old", "new", "busy", "idle"])
        #expect(sessions.map(\.state) == [.waiting, .waiting, .running, .idle])
    }

    @Test func aChatWithTwoProcessesShowsItsNewestStatus() {
        let sessions = AgentLists.live([live("a", pid: 1, status: "busy", at: 1), live("a", pid: 2, at: 2)])
        #expect(sessions.map(\.isRunning) == [false])
    }

    @Test func recentLeavesOutOpenAndArchivedChats() {
        let recent = AgentLists.recent([chat("a", at: 1), chat("b", at: 3), chat("c", archived: true), chat("d", at: 2, archived: nil)], live: AgentLists.live([live("a")]))
        #expect(recent.map(\.title) == ["b", "d"])
    }

    @Test func recentIsCapped() {
        let many = (0..<30).map { chat(String($0), at: Double($0)) }
        #expect(AgentLists.recent(many, live: []).count == AgentLists.recentLimit)
    }
}

struct AgentFileTests {
    @Test func readsOnlyLiveJSONFiles() {
        let folder = makeTemporaryDirectory()
        defer { deleteFile(folder) }
        writeText(#"{"pid":1,"sessionId":"a","status":"busy"}"#, to: folder.appendingPathComponent("1.json"))
        writeText(#"{"pid":2,"sessionId":"b","status":"busy"}"#, to: folder.appendingPathComponent("2.json"))
        writeText(#"{"pid":3,"sessionId":"c"}"#, to: folder.appendingPathComponent("3.key"))
        writeText("not json", to: folder.appendingPathComponent("4.json"))
        let result = LiveSessionReader(folder: folder, isAlive: { $0.pid != 2 }).read()
        #expect(result.records.map(\.sessionId) == ["a"])
        #expect(!result.isUnreadable)
    }

    @Test func aChangedFormatIsReportedButAnEmptyFolderIsNot() {
        let folder = makeTemporaryDirectory()
        defer { deleteFile(folder) }
        #expect(LiveSessionReader(folder: folder).read() == .init())
        writeText(#"{"process":1}"#, to: folder.appendingPathComponent("1.json"))
        #expect(LiveSessionReader(folder: folder).read().isUnreadable)
    }

    @Test func aReusedProcessNumberIsNotTheSession() {
        let own = ownProcessID()
        var record = LiveSessionRecord(pid: own, sessionId: "a")
        #expect(AgentProcess.isAlive(record))
        record.startedAt = 1000
        #expect(!AgentProcess.isAlive(record))
        #expect(!AgentProcess.isAlive(LiveSessionRecord(pid: .max, sessionId: "a")))
    }

    @Test func storedChatsAreReadAgainAfterAChange() {
        let root = makeTemporaryDirectory()
        defer { deleteFile(root) }
        makeFolder(named: "account", in: root)
        let account = root.appendingPathComponent("account")
        makeFolder(named: "org", in: account)
        let org = account.appendingPathComponent("org")
        let file = org.appendingPathComponent("local_a.json")
        writeText(#"{"sessionId":"local_a","title":"Old"}"#, to: file)
        writeText(#"{"sessionId":"local_b"}"#, to: org.appendingPathComponent("deleted_b.json"))
        let reader = StoredChatReader(folder: root)
        #expect(reader.read().map(\.title) == ["Old"])
        writeText(#"{"sessionId":"local_a","title":"New"}"#, to: file)
        #expect(reader.read().map(\.title) == ["New"])
    }
}

struct RunningBandTests {
    @Test func buildsKeepShowingBehindAMoreImportantActivity() {
        let activities = LiveActivityCenter()
        activities.post(.ciRunning(count: 2))
        activities.post(.pomodoro(isFocus: true, remaining: 60))
        #expect(activities.current == .pomodoro(isFocus: true, remaining: 60))
        #expect(activities.runningBuilds == 2)
        activities.clear(kindOf: .ciRunning(count: 0))
        #expect(activities.runningBuilds == 0)
    }

    @Test func everyCaptureAnimatesEvenTheSameKindTwice() {
        let activities = LiveActivityCenter()
        activities.post(.capture(.text))
        let first = activities.lastCapture
        activities.post(.capture(.text))
        #expect(activities.lastCapture?.kind == .text)
        #expect(activities.lastCapture != first)
    }
}

struct AgentWatchTests {
    @Test func onlyBusyThenIdleIsDone() {
        var watch = AgentWatch()
        let first = watch.newlyDone(in: [live("old"), live("a", status: "busy"), live("closed", status: "busy"), live("asks", status: "busy")])
        #expect(first.isEmpty)
        let second = watch.newlyDone(in: [live("old"), live("a"), live("asks", status: "waiting")])
        #expect(second == ["local_a"])
        // Announced once; a closed session that comes back idle is not news.
        let third = watch.newlyDone(in: [live("a"), live("closed"), live("asks")])
        #expect(third == ["local_asks"])
    }

    @Test func aWaitIsAnnouncedOnceUntilItEnds() {
        var watch = AgentWatch()
        func look(_ records: LiveSessionRecord...) -> Set<String> { watch.newlyWaiting(in: AgentLists.live(records)) }
        // Already waiting at the first look: not news.
        #expect(look(live("old", status: "waiting"), live("a", status: "busy")).isEmpty)
        #expect(look(live("old", status: "waiting"), live("a", status: "waiting")) == ["local_a"])
        #expect(look(live("old", status: "waiting"), live("a", status: "waiting")).isEmpty)
        // "old" was closed and "a" answered; "a" asking again is a new wait.
        #expect(look(live("a", status: "busy")).isEmpty)
        #expect(look(live("a", status: "waiting")) == ["local_a"])
    }
}

struct FinishedWorkTests {
    @Test func staysUntilClearedAndCountsASessionOnce() {
        let center = LiveActivityCenter()
        center.post(finished: FinishedWork(sessions: ["a"]), as: .agentsDone(count: 1), duration: 60)
        center.post(finished: FinishedWork(sessions: ["a", "b"]), as: .agentsDone(count: 2), duration: 60)
        center.post(finished: FinishedWork(builds: [7]), as: .ciPassed(repo: "app", count: 1), duration: 60)
        center.clear(kindOf: .agentsDone(count: 1))
        #expect(center.finished == FinishedWork(builds: [7], sessions: ["a", "b"]))
        #expect(center.edgeLight?.id == 3)
        center.clearFinished()
        #expect(center.finished == FinishedWork())
    }

    @Test func aFailureAtTheSameMomentKeepsTheLightOff() {
        let center = LiveActivityCenter()
        center.post(.ciFailed(repo: "app", count: 1), duration: 60)
        center.post(finished: FinishedWork(builds: [7]), as: .ciPassed(repo: "app", count: 1), duration: 60)
        #expect(center.edgeLight == nil)
        #expect(center.finished.builds == [7])
    }
}

struct AgentsWaitingTests {
    @Test func aFailedBuildWinsAndDoneLoses() {
        let waiting = LiveActivity.agentsWaiting(count: 1)
        #expect(LiveActivityResolver.resolve([.agentsDone(count: 1), .reviewRequested(repo: "app", count: 1), waiting]) == waiting)
        #expect(LiveActivityResolver.resolve([waiting, .ciFailed(repo: "app", count: 1)]) == .ciFailed(repo: "app", count: 1))
        #expect(FaceMood.resolve(isOpen: false, activity: waiting) == .alert)
    }

    @Test func openingTheNotchOnAWaitShowsTheAgents() {
        let waiting = LiveActivity.agentsWaiting(count: 1)
        #expect(DockTab.toOpen(selected: .music, enabled: [.island, .music, .agents], showing: waiting) == .agents)
        #expect(DockTab.toOpen(selected: .music, enabled: [.island, .music], showing: waiting) == .music)
        #expect(DockTab.toOpen(selected: .music, enabled: [.island, .music, .agents], showing: .agentsDone(count: 1)) == .music)
        #expect(DockTab.toOpen(selected: .music, enabled: [.island, .agents], showing: nil) == .island)
    }

    @Test func doneIsHeldBackOnlyWhenTheOthersFillTheRoom() {
        #expect(RunningBand.showsDone(1, running: 1, waiting: 0))
        #expect(RunningBand.showsDone(1, running: 0, waiting: 1))
        #expect(!RunningBand.showsDone(1, running: 1, waiting: 1))
        #expect(!RunningBand.showsDone(0, running: 0, waiting: 0))
    }
}

@MainActor
struct AgentServiceTests {
    @Test func aWaitIsAnnouncedAndGoesAwayWithTheAnswer() async throws {
        let home = makeTemporaryDirectory()
        defer { deleteFile(home) }
        let write = sessionWriter(in: home)
        write("busy")
        let settings = AppSettings(defaults: freshDefaults())
        let activities = LiveActivityCenter()
        let service = AgentService(settings: settings, activities: activities, home: home)
        service.start()
        try await wait { service.runningCount == 1 }

        write("waiting")
        try await wait { service.waitingCount == 1 }
        #expect(service.runningCount == 0)
        #expect(activities.current == .agentsWaiting(count: 1))
        // Looking at the notch doesn't answer the session.
        activities.clearFinished()
        #expect(service.waitingCount == 1)

        write("busy")
        try await wait { service.waitingCount == 0 }
        #expect(activities.current == nil)

        write("waiting")
        try await wait { service.waitingCount == 1 }
        settings.agentsBesideEyes = false
        try await wait { service.waitingCount == 0 }
        #expect(activities.current == nil)
    }

    @Test func aWaitIsHeardAndRemindedOfOnce() async throws {
        let home = makeTemporaryDirectory()
        defer { deleteFile(home) }
        let write = sessionWriter(in: home)
        write("busy")
        let settings = AppSettings(defaults: freshDefaults())
        var sounds = 0
        let service = AgentService(settings: settings, activities: LiveActivityCenter(), home: home, reminderDelay: 0.3, playSound: { sounds += 1 })
        service.start()
        try await wait { service.runningCount == 1 }

        write("waiting")
        try await wait { sounds == 1 }
        try await wait { sounds == 2 }
        try await Task.sleep(for: .milliseconds(700))
        #expect(sounds == 2)
    }

    @Test func anAnswerCancelsTheReminder() async throws {
        let home = makeTemporaryDirectory()
        defer { deleteFile(home) }
        let write = sessionWriter(in: home)
        write("busy")
        let settings = AppSettings(defaults: freshDefaults())
        let activities = LiveActivityCenter()
        var sounds = 0
        let service = AgentService(settings: settings, activities: activities, home: home, reminderDelay: 2, playSound: { sounds += 1 })
        service.start()
        try await wait { service.runningCount == 1 }
        write("waiting")
        try await wait { sounds == 1 }
        write("busy")
        try await wait { service.waitingCount == 0 }
        try await Task.sleep(for: .milliseconds(2300))
        #expect(sounds == 1)
        #expect(activities.current == nil)
    }

    @Test func withTheSoundOffItIsOnlyShown() async throws {
        let home = makeTemporaryDirectory()
        defer { deleteFile(home) }
        let write = sessionWriter(in: home)
        write("busy")
        let settings = AppSettings(defaults: freshDefaults())
        settings.agentSound = false
        let activities = LiveActivityCenter()
        var sounds = 0
        let service = AgentService(settings: settings, activities: activities, home: home, playSound: { sounds += 1 })
        service.start()
        try await wait { service.runningCount == 1 }
        write("waiting")
        try await wait { activities.current == .agentsWaiting(count: 1) }
        #expect(sounds == 0)
    }

    /// Gives file events up to five seconds to arrive.
    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(condition())
    }
}
