import Foundation
import IOKit
import IOKit.ps
import Observation

/// Battery state parsed from an IOKit power-source description.
struct PowerSnapshot: Equatable {
    var percent: Int
    var onAC: Bool
    var isCharging: Bool
    /// Wear level, when the battery reports its capacities.
    var healthPercent: Int?

    init(percent: Int, onAC: Bool, isCharging: Bool, healthPercent: Int? = nil) {
        self.percent = percent
        self.onAC = onAC
        self.isCharging = isCharging
        self.healthPercent = healthPercent
    }

    init?(description: [String: Any]) {
        guard let current = description[kIOPSCurrentCapacityKey] as? Int,
              let max = description[kIOPSMaxCapacityKey] as? Int, max > 0 else { return nil }
        percent = Int((Double(current) / Double(max) * 100).rounded())
        onAC = (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
        isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
    }
}

/// Battery wear: how much charge the battery holds now compared with when it was new.
enum BatteryHealth {
    static func percent(maxCapacity: Int, designCapacity: Int) -> Int? {
        guard designCapacity > 0, maxCapacity > 0 else { return nil }
        return min(100, Int((Double(maxCapacity) / Double(designCapacity) * 100).rounded()))
    }
}

/// Publishes battery state and posts a short wing when the charger is plugged or unplugged.
@Observable
final class PowerService {
    /// Published only when it changes, so an unchanged reading redraws nothing.
    private(set) var snapshot: PowerSnapshot?
    /// Hears about every reading after the first, changed or not.
    @ObservationIgnored var onReading: ((PowerSnapshot) -> Void)?

    private let activities: LiveActivityCenter
    @ObservationIgnored private var runLoopSource: CFRunLoopSource?

    static let plugEventSeconds: TimeInterval = 3.5

    init(activities: LiveActivityCenter) {
        self.activities = activities
    }

    func start() {
        snapshot = Self.read()
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<PowerService>.fromOpaque(context).takeUnretainedValue().refresh()
        }, context)?.takeRetainedValue() else { return }
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }

    deinit {
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .defaultMode) }
    }

    private func refresh() {
        let previous = snapshot
        guard let next = Self.read() else { return }
        if next != snapshot { snapshot = next }
        onReading?(next)
        if let previous, previous.onAC != next.onAC {
            activities.post(.power(charging: next.onAC, percent: next.percent), duration: Self.plugEventSeconds)
        }
    }

    /// The internal battery, or nil on Macs without one.
    private static func read() -> PowerSnapshot? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  (description[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            var snapshot = PowerSnapshot(description: description)
            snapshot?.healthPercent = readHealth()
            return snapshot
        }
        return nil
    }

    /// Reads capacities from the battery's IORegistry entry. Apple silicon reports the
    /// real full-charge capacity as "AppleRawMaxCapacity"; Intel Macs as "MaxCapacity".
    private static func readHealth() -> Int? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func integer(_ key: String) -> Int? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Int
        }
        guard let design = integer("DesignCapacity"),
              let max = integer("AppleRawMaxCapacity") ?? integer("MaxCapacity") else { return nil }
        return BatteryHealth.percent(maxCapacity: max, designCapacity: design)
    }
}
