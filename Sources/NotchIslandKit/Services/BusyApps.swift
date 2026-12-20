import Foundation

/// An app as the user knows it, whichever of its processes does the work.
struct BusyApp: Hashable {
    let name: String
    /// The app's bundle, for its icon; nil for a command line program.
    let bundle: String?

    init(name: String, bundle: String?) {
        self.name = name
        self.bundle = bundle
    }

    /// Helpers sit inside their app's bundle, so the outermost app in the path is the one to name.
    init(executable path: String) {
        let parts = path.split(separator: "/")
        if let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) {
            self.init(name: String(parts[index].dropLast(4)), bundle: "/" + parts[...index].joined(separator: "/"))
        } else {
            let file = parts.last.map(String.init) ?? path
            // "com.apple.WebKit.WebContent" reads better as "WebContent".
            self.init(name: file.hasPrefix("com.") ? file.split(separator: ".").last.map(String.init) ?? file : file, bundle: nil)
        }
    }
}

struct BusyAppAlert: Equatable {
    let app: BusyApp
    /// Of one processor core, as in Activity Monitor: 250 is two and a half cores.
    let percent: Int

    static let displaySeconds: TimeInterval = 8
}

/// Decides when an app has kept the processor busy for too long. Sooner on battery, where it
/// costs the most; a long build on a plugged-in Mac is usually wanted.
struct BusyAppWatch {
    /// Cores in use from which an app counts as busy. Just under one, because a program stuck
    /// in a loop shares its core with others now and then.
    static let busyShare = 0.9
    static let batterySeconds: TimeInterval = 3 * 60
    static let powerSeconds: TimeInterval = 10 * 60
    static let quietSeconds: TimeInterval = 60 * 60
    /// Timers may fire a little early; that shouldn't cost another whole look.
    static let slack: TimeInterval = 5

    private struct Stretch {
        var seconds: TimeInterval = 0
        var coreSeconds: TimeInterval = 0
    }

    private var stretches: [BusyApp: Stretch] = [:]
    private var lastAlert: [BusyApp: TimeInterval] = [:]

    /// - Parameters:
    ///   - shares: cores used by each app, on average over the last `seconds`.
    ///   - now: seconds on a clock that only moves forward.
    /// - Returns: the busiest app worth telling about. Another one gets its turn at the next look.
    mutating func look(_ shares: [BusyApp: Double], seconds: TimeInterval, onBattery: Bool, now: TimeInterval) -> BusyAppAlert? {
        let previous = stretches
        stretches = shares.filter { $0.value >= Self.busyShare }.reduce(into: [:]) { result, entry in
            var stretch = previous[entry.key] ?? Stretch()
            stretch.seconds += seconds
            stretch.coreSeconds += entry.value * seconds
            result[entry.key] = stretch
        }
        lastAlert = lastAlert.filter { now - $0.value < Self.quietSeconds - Self.slack }
        let needed = (onBattery ? Self.batterySeconds : Self.powerSeconds) - Self.slack
        let due = stretches.filter { $0.value.seconds >= needed && lastAlert[$0.key] == nil }
        guard let (app, stretch) = due.max(by: { $0.value.coreSeconds / $0.value.seconds < $1.value.coreSeconds / $1.value.seconds }) else { return nil }
        lastAlert[app] = now
        return BusyAppAlert(app: app, percent: Int((stretch.coreSeconds / stretch.seconds * 100).rounded()))
    }

    /// Nobody measured for a while, so every stretch starts over. The hour of quiet stays.
    mutating func interrupt() {
        stretches = [:]
    }
}

/// Processor time from the kernel. Other users' processes, such as WindowServer, can't be read.
enum ProcessTimes {
    /// Seconds of processor time each process has used since it started.
    static func read() -> [Int32: TimeInterval] {
        // Room for processes that start between the two calls.
        var pids = [Int32](repeating: 0, count: max(0, Int(proc_listallpids(nil, 0))) + 64)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size)))
        var times: [Int32: TimeInterval] = [:]
        for pid in pids.prefix(max(0, count)) where pid > 0 {
            var info = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            if result == 0 { times[pid] = TimeInterval(info.ri_user_time + info.ri_system_time) * secondsPerTick }
        }
        return times
    }

    static func executable(of pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    private static let secondsPerTick: TimeInterval = {
        var timebase = mach_timebase_info()
        mach_timebase_info(&timebase)
        return TimeInterval(timebase.numer) / TimeInterval(timebase.denom) / 1e9
    }()
}
