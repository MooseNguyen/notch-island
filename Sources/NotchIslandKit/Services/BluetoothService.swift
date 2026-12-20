import Foundation
import Observation

struct BatteryReading: Equatable {
    /// "L", "R", "Case" for earbuds; nil for a device with one battery.
    let label: String?
    let percent: Int
}

struct BluetoothDevice: Equatable, Identifiable {
    let name: String
    /// system_profiler's minor type, e.g. "Headphones", "Mouse".
    let kind: String?
    let batteries: [BatteryReading]

    var id: String { name }

    var symbol: String {
        switch kind?.lowercased() {
        case "headphones", "headset": return "headphones"
        case "mouse": return "computermouse"
        case "keyboard": return "keyboard"
        case "trackpad": return "hand.point.up.left"
        case "speaker": return "hifispeaker"
        case "gamepad", "gamecontroller": return "gamecontroller"
        default: return "dot.radiowaves.left.and.right"
        }
    }

    /// "L 100% · R 90% · Case 75%", "42%", or nil when the device reports no battery.
    var batterySummary: String? {
        guard !batteries.isEmpty else { return nil }
        return batteries
            .map { reading in (reading.label.map { $0 + " " } ?? "") + String(reading.percent) + "%" }
            .joined(separator: " · ")
    }
}

/// Reads `system_profiler SPBluetoothDataType -json`. That tool already knows each connected
/// device's battery, and using it avoids asking for Bluetooth permission. Only names, kinds
/// and battery levels are kept; addresses and serial numbers are ignored.
enum BluetoothParser {
    static let command = Command(executable: "/usr/sbin/system_profiler", arguments: ["SPBluetoothDataType", "-json"], timeout: 10)
    /// Devices listed under the Mac battery.
    static let maxShown = 3

    private static let batteryKeys: [(key: String, label: String?)] = [
        ("device_batteryLevelMain", nil),
        ("device_batteryLevelLeft", "L"),
        ("device_batteryLevelRight", "R"),
        ("device_batteryLevelCase", "Case"),
    ]

    static func connectedDevices(json: Data) -> [BluetoothDevice] {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        return controllers.flatMap { controller -> [BluetoothDevice] in
            let entries = controller["device_connected"] as? [[String: Any]] ?? []
            return entries.flatMap { entry in
                entry.compactMap { name, value -> BluetoothDevice? in
                    guard let info = value as? [String: Any] else { return nil }
                    let batteries = batteryKeys.compactMap { key, label -> BatteryReading? in
                        guard let text = info[key] as? String,
                              let percent = Int(text.trimmingCharacters(in: CharacterSet(charactersIn: "% "))) else { return nil }
                        return BatteryReading(label: label, percent: percent)
                    }
                    return BluetoothDevice(name: name, kind: info["device_minorType"] as? String, batteries: batteries)
                }
            }
        }
    }
}

/// Connected Bluetooth devices and their batteries for the Mac card. Reads only while the
/// Island tab is visible, once a minute, off the main thread.
@Observable
final class BluetoothService {
    /// Published only when they change, so an unchanged reading redraws nothing.
    private(set) var devices: [BluetoothDevice] = []
    /// Hears about every reading, changed or not.
    @ObservationIgnored var onReading: (([BluetoothDevice]) -> Void)?

    static let refreshInterval: TimeInterval = 60

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var backgroundTimer: Timer?
    /// Slow reads for battery alerts while the Island tab is closed.
    static let backgroundInterval: TimeInterval = 300
    @ObservationIgnored private var inFlight = false

    @ObservationIgnored private var viewers = ViewerCount()
    private let read: () -> [BluetoothDevice]

    /// - Parameter read: takes a few seconds, so it runs off the main thread.
    init(read: @escaping () -> [BluetoothDevice] = BluetoothService.readDevices) {
        self.read = read
    }

    func setVisible(_ visible: Bool) {
        switch viewers.set(visible) {
        case .unchanged: return
        case .stopped:
            timer?.invalidate()
            timer = nil
            return
        case .started: break
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 5
    }

    func setBackgroundPolling(_ enabled: Bool) {
        backgroundTimer?.invalidate()
        backgroundTimer = nil
        guard enabled else { return }
        refresh()
        backgroundTimer = Timer.scheduledTimer(withTimeInterval: Self.backgroundInterval, repeats: true) { [weak self] _ in self?.refresh() }
        backgroundTimer?.tolerance = 30
    }

    deinit {
        timer?.invalidate()
        backgroundTimer?.invalidate()
    }

    private func refresh() {
        guard !inFlight else { return }
        inFlight = true
        DispatchQueue.global(qos: .utility).async { [weak self, read] in
            let devices = read()
            DispatchQueue.main.async {
                self?.inFlight = false
                self?.apply(devices)
            }
        }
    }

    func apply(_ devices: [BluetoothDevice]) {
        if devices != self.devices { self.devices = devices }
        onReading?(devices)
    }

    static func readDevices() -> [BluetoothDevice] {
        let output = CommandRunner.run(BluetoothParser.command) ?? ""
        return BluetoothParser.connectedDevices(json: Data(output.utf8))
    }
}
