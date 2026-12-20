import Darwin
import Foundation
import Observation

/// Cumulative CPU ticks across all cores.
struct CPUTicks: Equatable {
    var user: UInt64
    var system: UInt64
    var idle: UInt64
    var nice: UInt64

    var busy: UInt64 { user + system + nice }
    var total: UInt64 { busy + idle }

    static func usagePercent(from previous: CPUTicks, to current: CPUTicks) -> Int {
        let total = current.total &- previous.total
        guard total > 0, current.total > previous.total else { return 0 }
        let busy = current.busy &- previous.busy
        return Int((Double(busy) / Double(total) * 100).rounded())
    }

    static func read() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return CPUTicks(
            user: UInt64(info.cpu_ticks.0),
            system: UInt64(info.cpu_ticks.1),
            idle: UInt64(info.cpu_ticks.2),
            nice: UInt64(info.cpu_ticks.3)
        )
    }
}

/// The system's thermal pressure. macOS exposes levels, not degrees, without private APIs.
struct ThermalLevel: Equatable {
    let state: ProcessInfo.ThermalState

    init(_ state: ProcessInfo.ThermalState) {
        self.state = state
    }

    var label: String {
        switch state {
        case .nominal: return "Normal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
}

/// CPU, memory and network use, sampled only while someone is looking.
@Observable
final class SystemStats {
    private(set) var cpuPercent = 0
    private(set) var memoryUsed: UInt64 = 0
    private(set) var thermal = ThermalLevel(ProcessInfo.processInfo.thermalState)
    private(set) var network = NetworkRate(download: 0, upload: 0)
    let memoryTotal = ProcessInfo.processInfo.physicalMemory

    static let interval: TimeInterval = 2

    @ObservationIgnored private var previous: CPUTicks?
    @ObservationIgnored private var previousNetwork: (counters: [UInt16: NetworkCounters], at: TimeInterval)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var viewers = 0

    func beginWatching() {
        viewers += 1
        guard timer == nil else { return }
        previous = CPUTicks.read()
        previousNetwork = nil
        network = NetworkRate(download: 0, upload: 0)
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in self?.sample() }
        timer?.tolerance = 0.5
    }

    func endWatching() {
        viewers = max(0, viewers - 1)
        guard viewers == 0 else { return }
        timer?.invalidate()
        timer = nil
    }

    private func sample() {
        if let current = CPUTicks.read() {
            if let previous {
                let percent = CPUTicks.usagePercent(from: previous, to: current)
                if percent != cpuPercent { cpuPercent = percent }
            }
            previous = current
        }
        if let used = Self.usedMemory(), used != memoryUsed { memoryUsed = used }
        if let counters = NetworkCounters.read() {
            let now = ProcessInfo.processInfo.systemUptime
            if let previousNetwork {
                let rate = NetworkRate(from: previousNetwork.counters, to: counters, seconds: now - previousNetwork.at)
                if rate != network { network = rate }
            }
            previousNetwork = (counters, now)
        }
        let thermal = ThermalLevel(ProcessInfo.processInfo.thermalState)
        if thermal != self.thermal { self.thermal = thermal }
    }

    var memoryFraction: Double {
        memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0
    }

    /// Active + wired + compressed pages, which is close to Activity Monitor's "Memory Used".
    private static func usedMemory() -> UInt64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return pages * UInt64(vm_kernel_page_size)
    }
}
