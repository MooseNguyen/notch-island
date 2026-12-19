import Testing
@testable import NotchIslandKit

struct TerminalJobsTests {
    /// pid ppid pgid tpgid uid tty etime command
    let listing = """
     1     0     1     0     0 ??       10-00:00:00 /sbin/launchd
     100     1   100     0   501 ??       01:00:00 /Applications/Visual Studio Code.app/Contents/MacOS/Code
     101   100   100     0   501 ??       01:00:00 /Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper.app/Contents/MacOS/Code Helper --type=utility
     110   101   110   120   501 ttys001  59:00 /bin/zsh -il
     120   110   120   120   501 ttys001     02:05:09 npm run dev
     121   120   120   120   501 ttys001     02:05:08 /opt/homebrew/bin/node server.js
     130   101   130   130   501 ttys002  10:00 /bin/zsh -il
     200     1   200     0   501 ??       01:00:00 /Users/me/Library/Application Support/iTerm2/iTermServer-3.5.4 /Users/me/iterm2.sock
     201   200   201   203     0 ttys003  30:00 login -fp me
     202   201   202   203   501 ttys003  30:00 -zsh
     203   202   203   203   501 ttys003     00:42 /opt/homebrew/bin/python3 -m http.server
     204   202   204   203   501 ttys003     00:50 sleep 100
     300     1   300   300   502 ttys004     00:10 vim
    """

    @Test func listsTheForegroundCommandOfEachOwnTerminalNewestFirst() {
        let jobs = TerminalJobs.parse(listing, currentUser: 501)
        #expect(jobs == [
            TerminalJob(pid: 203, title: "python3 -m http.server", seconds: 42, host: TerminalHost(name: "iTerm", appPath: nil)),
            TerminalJob(pid: 120, title: "npm run dev", seconds: 7509, host: TerminalHost(name: "Visual Studio Code", appPath: "/Applications/Visual Studio Code.app")),
        ])
    }

    @Test func looksPastHelpersForTheAppWithTheWindow() {
        let jobs = TerminalJobs.parse("""
        10 1 10 0 501 ?? 01:00 /Applications/Claude.app/Contents/MacOS/Claude
        11 10 11 0 501 ?? 01:00 /Users/me/Library/Application Support/Claude/claude.app/Contents/MacOS/claude --resume
        12 11 12 12 501 ttys001 00:05 npm test
        """, currentUser: 501)
        #expect(jobs.first?.host == TerminalHost(name: "Claude", appPath: "/Applications/Claude.app"))
    }

    @Test func aShellAtItsPromptIsNotACommand() {
        for idle in ["-zsh", "/bin/zsh -il", "bash", "login -fp me", "/bin/bash --init-file /Applications/Visual Studio Code.app/Contents/Resources/shellIntegration-bash.sh"] {
            #expect(TerminalJobs.isIdleShell(idle), "\(idle)")
        }
        for busy in ["/bin/bash deploy.sh", "/bin/zsh -l -c npm test", "node", "/opt/homebrew/bin/fishnet"] {
            #expect(!TerminalJobs.isIdleShell(busy), "\(busy)")
        }
    }

    @Test func readsElapsedTimes() {
        #expect(TerminalJobs.seconds("00:42") == 42)
        #expect(TerminalJobs.seconds("02:05:09") == 7509)
        #expect(TerminalJobs.seconds("3-01:00:00") == 262_800)
        #expect(TerminalJobs.seconds("-") == nil)
    }

    @Test func agesAreShort() {
        func age(_ seconds: Int) -> String { TerminalJob(pid: 1, title: "", seconds: seconds, host: nil).ageLabel }
        #expect([age(42), age(600), age(7509), age(262_800)] == ["42s", "10m", "2h 5m", "3d"])
    }
}

struct DockerTests {
    @Test func readsRunningContainers() {
        let output = "a1\tkafka1\tregistry.local:5000/cp-kafka:7.4\tUp 3 minutes (healthy)\nb2\tvault\tvault:1.19\tUp 2 hours\nbroken line\n"
        let containers = DockerPS.parse(output)
        #expect(containers.map(\.name) == ["kafka1", "vault"])
        #expect(containers.first?.image == "registry.local:5000/cp-kafka:7.4")
        #expect(containers.map(\.health) == [.healthy, .running])
    }

    @Test func unhealthyIsNotMistakenForHealthy() {
        func health(_ status: String) -> DockerContainer.Health { DockerContainer(id: "1", name: "", image: "", status: status).health }
        #expect(health("Up 1 minute (unhealthy)") == .unhealthy)
        #expect(health("Up 1 second (health: starting)") == .starting)
        #expect(health("Up 1 hour (Paused)") == .paused)
    }
}

struct InstalledProgramsTests {
    @Test func tellsDevServersFromSystemPorts() {
        for path in ["/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter", "/usr/libexec/rapportd", "/Applications/Figma.app/Contents/MacOS/Figma", "/Users/me/Applications/A.app/x", "/Users/me/Library/Application Support/Claude/claude-code/claude.app/Contents/MacOS/claude"] {
            #expect(InstalledPrograms.contains(path, home: "/Users/me"))
        }
        for path in ["/opt/homebrew/bin/node", "/usr/bin/python3", "/Library/Java/JavaVirtualMachines/jdk/Contents/Home/bin/java", "/Users/me/Dev/app/server"] {
            #expect(!InstalledPrograms.contains(path, home: "/Users/me"))
        }
    }
}
