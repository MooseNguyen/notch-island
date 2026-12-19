import Foundation

/// An external tool run directly (never through a shell), so arguments such as folder names
/// can't inject commands.
struct Command {
    let executable: String
    let arguments: [String]
    /// Extra environment variables, added to the app's own environment.
    var environment: [String: String]? = nil
    let timeout: TimeInterval
    /// False for commands whose output isn't needed (pull), so child processes that keep the
    /// pipe open can't hold up the result.
    var capturesOutput = true
}

/// Runs a `Command` and waits for it. Blocking: call it off the main thread.
enum CommandRunner {
    /// The command's standard output, or nil if it could not start, failed or timed out.
    static func run(_ command: Command) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.executable)
        process.arguments = command.arguments
        if let extra = command.environment {
            process.environment = ProcessInfo.processInfo.environment.merging(extra) { _, new in new }
        }
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = command.capturesOutput ? pipe : FileHandle.nullDevice

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }

        // Read concurrently so a full pipe never blocks the child.
        let output = OutputBox()
        let readDone = DispatchSemaphore(value: 0)
        do {
            try process.run()
        } catch {
            return nil
        }
        if command.capturesOutput {
            // A thread of its own: a blocking read on GCD's shared pool can wait behind other
            // blocked work (many commands at once) and miss the deadline below.
            let reader = Thread {
                output.data = pipe.fileHandleForReading.readDataToEndOfFile()
                readDone.signal()
            }
            reader.qualityOfService = .utility
            reader.start()
        } else {
            readDone.signal()
        }

        guard finished.wait(timeout: .now() + command.timeout) == .success else {
            process.terminate()
            return nil
        }
        // A grandchild may still hold the pipe; don't wait for it forever.
        guard readDone.wait(timeout: .now() + 1) == .success,
              process.terminationStatus == 0 else { return nil }
        return String(data: output.data, encoding: .utf8) ?? ""
    }

    private final class OutputBox: @unchecked Sendable {
        var data = Data()
    }
}

/// The git commands the Dev tab runs.
enum GitCommand {
    static let executable = "/usr/bin/git"

    static func status(repo: URL) -> Command {
        // GIT_OPTIONAL_LOCKS=0: a background status must not take the index lock from the user.
        git(repo, ["status", "--porcelain=v2", "--branch"], extraEnvironment: ["GIT_OPTIONAL_LOCKS": "0"], timeout: 5)
    }

    static func lastCommit(repo: URL) -> Command {
        git(repo, ["log", "-1", "--format=%ct%x00%s"], timeout: 5)
    }

    static func originURL(repo: URL) -> Command {
        git(repo, ["config", "--get", "remote.origin.url"], timeout: 5)
    }

    /// `--ff-only`: one click must not create a merge commit, rewrite commits or leave conflicts;
    /// git refuses instead. The long timeout keeps it from being cut off while it writes files.
    static func pull(repo: URL) -> Command {
        // Apps start without Homebrew's folders, where filters such as git-lfs live.
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin") + ":/opt/homebrew/bin:/usr/local/bin"
        var command = git(repo, ["pull", "--ff-only", "--quiet"], extraEnvironment: ["PATH": path], timeout: 120)
        command.capturesOutput = false
        return command
    }

    /// `core.fsmonitor=false`: a repository's config can name a program that `git status` runs;
    /// a repo dropped into the Dev folder must not get to run code just by being listed.
    /// `GIT_TERMINAL_PROMPT=0`: never wait for a password nobody can type.
    private static func git(_ repo: URL, _ arguments: [String], extraEnvironment: [String: String] = [:], timeout: TimeInterval) -> Command {
        Command(
            executable: executable,
            arguments: ["-c", "core.fsmonitor=false", "-C", repo.path] + arguments,
            environment: extraEnvironment.merging(["GIT_TERMINAL_PROMPT": "0"]) { current, _ in current },
            timeout: timeout
        )
    }
}
