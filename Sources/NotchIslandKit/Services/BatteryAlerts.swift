import Foundation
import Foundation

enum BatteryAlert: Equatable {
    case macLow(percent: Int)
    case macFull
    case deviceLow(name: String, percent: Int)

    static let displaySeconds: TimeInterval = 5
}

/// Decides when a battery is worth a wing. Each threshold warns once and re-arms only after
/// the battery is 5 % above it again, so a level wobbling around 20 % doesn't nag.
struct BatteryAlerts {
    var lowPercent: Int
    static let criticalPercent = 10
    static let rearmMargin = 5

    private var firedMac: Set<Int> = []
    /// False until a reading below 100 %, so launching on a full battery says nothing.
    private var fullArmed = false
    private var firedDevices: Set<String> = []

    init(lowPercent: Int) {
        self.lowPercent = lowPercent
    }

    private var macThresholds: [Int] {
        lowPercent > Self.criticalPercent ? [lowPercent, Self.criticalPercent] : [lowPercent]
    }

    mutating func update(mac: PowerSnapshot) -> BatteryAlert? {
        firedMac = firedMac.filter { mac.percent < $0 + Self.rearmMargin }
        if mac.percent < 100 { fullArmed = true }
        if mac.onAC {
            guard fullArmed, mac.percent >= 100 else { return nil }
            fullArmed = false
            return .macFull
        }
        let crossed = macThresholds.filter { mac.percent <= $0 && !firedMac.contains($0) }
        guard !crossed.isEmpty else { return nil }
        // Falling past both at once warns once and uses up both.
        firedMac.formUnion(macThresholds.filter { mac.percent <= $0 })
        return .macLow(percent: mac.percent)
    }

    mutating func update(devices: [BluetoothDevice]) -> [BatteryAlert] {
        firedDevices.formIntersection(devices.map(\.name))
        var alerts: [BatteryAlert] = []
        for device in devices {
            guard let lowest = device.batteries.map(\.percent).min() else { continue }
            if lowest >= lowPercent + Self.rearmMargin {
                firedDevices.remove(device.name)
            } else if lowest <= lowPercent, !firedDevices.contains(device.name) {
                firedDevices.insert(device.name)
                alerts.append(.deviceLow(name: device.name, percent: lowest))
            }
        }
        return alerts
    }
}

/// Watches the Mac battery and Bluetooth devices and shows a wing when one runs low or the
/// Mac finishes charging. While on, Bluetooth is read every 5 minutes in the background.
final class BatteryAlertService {
    private var alerts: BatteryAlerts
    private var settingObserver: ValueObserver<Bool>?

    init(power: PowerService, bluetooth: BluetoothService, settings: AppSettings, activities: LiveActivityCenter) {
        alerts = BatteryAlerts(lowPercent: settings.batteryAlertPercent)
        let post: (BatteryAlert?) -> Void = { alert in
            guard let alert, settings.batteryAlerts else { return }
            activities.post(.batteryAlert(alert), duration: BatteryAlert.displaySeconds)
        }
        // Every reading counts, not only changed ones: the level to warn at may have moved.
        power.onReading = { [weak self] snapshot in
            self?.alerts.lowPercent = settings.batteryAlertPercent
            post(self?.alerts.update(mac: snapshot))
        }
        bluetooth.onReading = { [weak self] devices in
            self?.alerts.lowPercent = settings.batteryAlertPercent
            post(self?.alerts.update(devices: devices).first)
        }
        if let snapshot = power.snapshot { post(alerts.update(mac: snapshot)) }
        bluetooth.setBackgroundPolling(settings.batteryAlerts)
        settingObserver = ValueObserver({ settings.batteryAlerts }) { bluetooth.setBackgroundPolling($0) }
    }
}
