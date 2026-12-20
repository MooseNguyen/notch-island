import Testing
@testable import NotchIslandKit

struct MacBatteryAlertTests {
    func mac(_ percent: Int, onAC: Bool = false) -> PowerSnapshot {
        PowerSnapshot(percent: percent, onAC: onAC, isCharging: onAC && percent < 100)
    }

    @Test func warnsOnceAtTheLowThreshold() {
        var alerts = BatteryAlerts(lowPercent: 20)
        #expect(alerts.update(mac: mac(50)) == nil)
        #expect(alerts.update(mac: mac(20)) == .macLow(percent: 20))
        #expect(alerts.update(mac: mac(19)) == nil)
        #expect(alerts.update(mac: mac(10)) == .macLow(percent: 10))
        #expect(alerts.update(mac: mac(5)) == nil)
    }

    @Test func dropsPastBothThresholdsGiveOneAlert() {
        var alerts = BatteryAlerts(lowPercent: 20)
        #expect(alerts.update(mac: mac(8)) == .macLow(percent: 8))
        #expect(alerts.update(mac: mac(7)) == nil)
    }

    @Test func noLowAlertWhilePluggedIn() {
        var alerts = BatteryAlerts(lowPercent: 20)
        #expect(alerts.update(mac: mac(15, onAC: true)) == nil)
    }

    @Test func rearmsOnlyAfterChargingFivePercentAbove() {
        var alerts = BatteryAlerts(lowPercent: 20)
        _ = alerts.update(mac: mac(20))
        _ = alerts.update(mac: mac(24, onAC: true))
        #expect(alerts.update(mac: mac(20)) == nil)
        _ = alerts.update(mac: mac(25, onAC: true))
        #expect(alerts.update(mac: mac(20)) == .macLow(percent: 20))
    }

    @Test func fullOnceAfterChargingButNotAtLaunch() {
        var alerts = BatteryAlerts(lowPercent: 20)
        #expect(alerts.update(mac: mac(100, onAC: true)) == nil)
        _ = alerts.update(mac: mac(90))
        _ = alerts.update(mac: mac(95, onAC: true))
        #expect(alerts.update(mac: mac(100, onAC: true)) == .macFull)
        #expect(alerts.update(mac: mac(100, onAC: true)) == nil)
    }
}

struct DeviceBatteryAlertTests {
    func device(_ name: String, _ percents: Int...) -> BluetoothDevice {
        BluetoothDevice(name: name, kind: "Headphones", batteries: percents.map { BatteryReading(label: nil, percent: $0) })
    }

    @Test func warnsPerDeviceUsingItsLowestBattery() {
        var alerts = BatteryAlerts(lowPercent: 20)
        #expect(alerts.update(devices: [device("Buds", 80, 18), device("Mouse", 60)]) == [.deviceLow(name: "Buds", percent: 18)])
        #expect(alerts.update(devices: [device("Buds", 80, 17), device("Mouse", 20)]) == [.deviceLow(name: "Mouse", percent: 20)])
    }

    @Test func aDeviceThatLeavesAndComesBackLowWarnsAgain() {
        var alerts = BatteryAlerts(lowPercent: 20)
        _ = alerts.update(devices: [device("Buds", 10)])
        _ = alerts.update(devices: [])
        #expect(alerts.update(devices: [device("Buds", 10)]) == [.deviceLow(name: "Buds", percent: 10)])
    }

    @Test func devicesWithoutBatteriesAreIgnored() {
        var alerts = BatteryAlerts(lowPercent: 20)
        #expect(alerts.update(devices: [BluetoothDevice(name: "Speaker", kind: "Speaker", batteries: [])]).isEmpty)
    }

    @Test func alertSettingsDefaults() {
        let settings = AppSettings(defaults: freshDefaults())
        #expect(settings.batteryAlerts)
        #expect(settings.batteryAlertPercent == 20)
    }

    @Test func batteryAlertsOutrankThePlugEvent() {
        let alert = LiveActivity.batteryAlert(.macLow(percent: 20))
        #expect(LiveActivityResolver.resolve([.power(charging: false, percent: 20), alert]) == alert)
        #expect(alert.isWide)
    }
}

@MainActor
struct BatteryReadingTests {
    private static let buds = [BluetoothDevice(name: "Buds", kind: "Headphones", batteries: [BatteryReading(label: nil, percent: 25)])]

    @Test func raisingTheLevelWarnsAboutAnUnchangedBattery() {
        let settings = AppSettings(defaults: freshDefaults())
        let activities = LiveActivityCenter()
        let bluetooth = BluetoothService(read: { Self.buds })
        let alerts = BatteryAlertService(power: PowerService(activities: activities), bluetooth: bluetooth, settings: settings, activities: activities)
        withExtendedLifetime(alerts) {
            settings.batteryAlertPercent = 20
            bluetooth.apply(Self.buds)
            #expect(activities.current == nil)
            settings.batteryAlertPercent = 30
            bluetooth.apply(Self.buds)
            #expect(activities.current == .batteryAlert(.deviceLow(name: "Buds", percent: 25)))
        }
    }

    @Test func unchangedDevicesAreNotPublished() {
        let bluetooth = BluetoothService(read: { Self.buds })
        #expect(isChange(in: { bluetooth.devices }, by: { bluetooth.apply(Self.buds) }))
        #expect(!isChange(in: { bluetooth.devices }, by: { bluetooth.apply(Self.buds) }))
        #expect(bluetooth.devices == Self.buds)
    }
}
