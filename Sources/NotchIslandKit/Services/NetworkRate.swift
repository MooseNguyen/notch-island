import Darwin
import Foundation

/// Bytes an interface has received and sent since it came up.
struct NetworkCounters: Equatable {
    var received: UInt64
    var sent: UInt64

    /// 64-bit counters of every interface except loopback, keyed by interface index, or nil
    /// when the system won't say. (getifaddrs' counters are 32-bit and wrap at 4 GB.)
    static func read() -> [UInt16: NetworkCounters]? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &length, nil, 0) == 0 else { return nil }

        var counters: [UInt16: NetworkCounters] = [:]
        buffer.withUnsafeBytes { raw in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                let messageLength = Int(header.ifm_msglen)
                guard messageLength > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let info = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if info.ifm_flags & IFF_LOOPBACK == 0 {
                        counters[info.ifm_index] = NetworkCounters(received: info.ifm_data.ifi_ibytes, sent: info.ifm_data.ifi_obytes)
                    }
                }
                offset += messageLength
            }
        }
        return counters
    }
}

/// Download and upload speed in bytes per second.
struct NetworkRate: Equatable {
    var download: UInt64
    var upload: UInt64

    init(download: UInt64, upload: UInt64) {
        self.download = download
        self.upload = upload
    }

    /// Only interfaces present in both samples count; a counter that went backwards (the
    /// interface restarted) counts as nothing.
    init(from previous: [UInt16: NetworkCounters], to current: [UInt16: NetworkCounters], seconds: TimeInterval) {
        guard seconds > 0 else {
            self.init(download: 0, upload: 0)
            return
        }
        var received: UInt64 = 0
        var sent: UInt64 = 0
        for (index, now) in current {
            guard let before = previous[index] else { continue }
            if now.received >= before.received { received += now.received - before.received }
            if now.sent >= before.sent { sent += now.sent - before.sent }
        }
        self.init(download: UInt64((Double(received) / seconds).rounded()), upload: UInt64((Double(sent) / seconds).rounded()))
    }

    /// "40 KB/s", "1.2 MB/s", "13 MB/s" (decimal units, like Activity Monitor).
    static func label(_ bytesPerSecond: UInt64) -> String {
        let kilobytes = (Double(bytesPerSecond) / 1_000).rounded()
        if kilobytes < 1_000 { return "\(Int(kilobytes)) KB/s" }
        let megabytes = Double(bytesPerSecond) / 1_000_000
        if megabytes < 10 { return String(format: "%.1f MB/s", megabytes) }
        if megabytes < 1_000 { return "\(Int(megabytes.rounded())) MB/s" }
        return String(format: "%.1f GB/s", megabytes / 1_000)
    }
}
