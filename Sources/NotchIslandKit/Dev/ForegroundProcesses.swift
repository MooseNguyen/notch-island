import Darwin
import Foundation

/// The processes in the foreground of this user's terminals, asked from the kernel without their
/// command lines. Far cheaper than `ps`, so it can tell whether `ps` is worth running.
enum ForegroundProcesses {
    /// The leaders started at least `age` seconds before `now`: commands, and shells at a prompt.
    static func leaders(olderThan age: TimeInterval, now: Date = Date()) -> Set<Int32> {
        Set(processes().lazy.filter { process in
            let pid = process.kp_proc.p_pid
            let started = process.kp_proc.p_un.__p_starttime
            return process.kp_eproc.e_tdev != -1
                && process.kp_eproc.e_pgid == pid && process.kp_eproc.e_tpgid == pid
                && now.timeIntervalSince1970 - TimeInterval(started.tv_sec) >= age
        }.map(\.kp_proc.p_pid))
    }

    private static func processes() -> [kinfo_proc] {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
        let stride = MemoryLayout<kinfo_proc>.stride
        var size = 0
        guard sysctl(&query, 4, nil, &size, nil, 0) == 0 else { return [] }
        // Room for processes that start between the two calls.
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 16)
        size = list.count * stride
        guard sysctl(&query, 4, &list, &size, nil, 0) == 0 else { return [] }
        return Array(list.prefix(size / stride))
    }
}
