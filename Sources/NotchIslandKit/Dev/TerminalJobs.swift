import Foundation

/// A command running in the foreground of a terminal.
struct TerminalJob: Equatable, Identifiable {
    /// The process that leads the job.
    let pid: Int32
    /// The command line without the program's folder: "npm run dev".
    let title: String
    let seconds: Int
    let host: TerminalHost?
    /// The folder it runs in; filled in by `TerminalJobScanner`.
    var folder: String?

    var id: Int32 { pid }

    /// Only the program's name ("npm"): the arguments can hold a secret.
    var program: String {
        let first = title.prefix { $0 != " " }
        return String(first.split(separator: "/").last ?? first)
    }

    /// "45s", "12m", "2h 5m", "3d".
    var ageLabel: String { Self.age(seconds) }

    static func age(_ seconds: Int) -> String {
        if seconds < 60 { return String(seconds) + "s" }
        let minutes = seconds / 60
        if minutes < 60 { return String(minutes) + "m" }
        let hours = minutes / 60
        if hours < 24 { return String(hours) + "h " + String(minutes % 60) + "m" }
        return String(hours / 24) + "d"
    }
}

/// The app whose window a terminal is in.
struct TerminalHost: Equatable {
    let name: String
    /// nil for iTerm2, whose sessions belong to a helper outside the app.
    let appPath: String?

    static let iTermBundleID = "com.googlecode.iterm2"

    /// Whether this is the app at `bundlePath`.
    func matches(bundlePath: String?, bundleID: String?) -> Bool {
        guard let appPath else { return bundleID == Self.iTermBundleID }
        return bundlePath == appPath
    }
}

/// Finds foreground jobs in `ps` output. Command lines can hold secrets typed as arguments, so
/// they are only shown: never stored or logged.
enum TerminalJobs {
    static let command = Command(
        executable: "/bin/ps",
        arguments: ["-axww", "-o", "pid=,ppid=,pgid=,tpgid=,uid=,tty=,etime=,command="],
        timeout: 5
    )

    private struct Process {
        let pid: Int32, parent: Int32, group: Int32, foregroundGroup: Int32
        let uid: UInt32
        let hasTerminal: Bool
        let elapsed: Int
        let command: String
    }

    static func parse(_ output: String, currentUser: UInt32) -> [TerminalJob] {
        let processes = output.split(separator: "\n").compactMap(process)
        let byID = Dictionary(processes.map { ($0.pid, $0) }) { first, _ in first }
        return processes
            .filter { $0.hasTerminal && $0.uid == currentUser && $0.pid == $0.group && $0.group == $0.foregroundGroup }
            .filter { !isIdleShell($0.command) }
            .map { TerminalJob(pid: $0.pid, title: title($0.command), seconds: $0.elapsed, host: host(of: $0, in: byID)) }
            .sorted { ($0.seconds, $0.pid) < ($1.seconds, $1.pid) }
    }

    private static func process(_ line: Substring) -> Process? {
        let fields = line.split(separator: " ", maxSplits: 7, omittingEmptySubsequences: true)
        guard fields.count == 8, let pid = Int32(fields[0]), let parent = Int32(fields[1]),
              let group = Int32(fields[2]), let foreground = Int32(fields[3]), let uid = UInt32(fields[4]),
              let elapsed = seconds(fields[6]) else { return nil }
        return Process(
            pid: pid, parent: parent, group: group, foregroundGroup: foreground, uid: uid,
            hasTerminal: fields[5] != "??", elapsed: elapsed, command: fields[7].trimmingCharacters(in: .whitespaces)
        )
    }

    /// `[[dd-]hh:]mm:ss`
    static func seconds(_ elapsed: Substring) -> Int? {
        let parts = elapsed.split(separator: "-")
        guard let clock = parts.last, parts.count <= 2 else { return nil }
        let days = parts.count == 2 ? Int(parts[0]) : 0
        let units = clock.split(separator: ":").map { Int($0) }
        guard let days, !units.isEmpty, units.allSatisfy({ $0 != nil }) else { return nil }
        return days * 86_400 + units.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    private static let shells: Set<String> = ["zsh", "bash", "fish", "sh", "dash", "ksh", "tcsh", "nu", "login"]

    /// A shell at its prompt, as opposed to one running a script or `-c` command.
    static func isIdleShell(_ command: String) -> Bool {
        let words = command.split(separator: " ")
        guard let first = words.first else { return true }
        // Login shells are named "-zsh".
        let name = (first.split(separator: "/").last ?? first).drop { $0 == "-" }
        guard shells.contains(String(name)) else { return false }
        let arguments = words.dropFirst()
        // Editors start bash and fish with a start-up file of their own.
        if name == "login" || arguments.contains(where: { $0 == "--init-file" || $0 == "--init-command" }) { return true }
        return arguments.allSatisfy { $0.hasPrefix("-") } && !arguments.contains("-c")
    }

    private static func title(_ command: String) -> String {
        guard command.hasPrefix("/") else { return command }
        let program = command.prefix { $0 != " " }
        return String(program.split(separator: "/").last ?? program) + command.dropFirst(program.count)
    }

    private static func host(of process: Process, in byID: [Int32: Process]) -> TerminalHost? {
        var current = process
        // A chain of parents is short; the limit guards against a loop in an inconsistent list.
        for _ in 0..<32 {
            guard let parent = byID[current.parent] else { return nil }
            current = parent
            // Shells and `login` have a terminal of their own; the app above them doesn't.
            if current.hasTerminal { continue }
            // An app bundle inside Library is a helper of the app further up.
            if let end = current.command.range(of: ".app/Contents/"), !current.command[..<end.lowerBound].contains("/Library/") {
                let path = String(current.command[..<end.lowerBound])
                return TerminalHost(name: path.components(separatedBy: "/").last ?? path, appPath: path + ".app")
            }
            if current.command.contains("/iTermServer-") { return TerminalHost(name: "iTerm", appPath: nil) }
        }
        return nil
    }
}
