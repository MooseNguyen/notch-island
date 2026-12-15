import Testing
@testable import NotchIslandKit

struct BluetoothTests {
    let json = """
    {"SPBluetoothDataType":[{
      "controller_properties":{"controller_state":"attrib_on"},
      "device_connected":[
        {"Jane's AirPods":{"device_minorType":"Headphones","device_batteryLevelLeft":"100%","device_batteryLevelRight":"90%","device_batteryLevelCase":"75%","device_serialNumber":"X"}},
        {"Magic Mouse":{"device_minorType":"Mouse","device_batteryLevelMain":"42%"}},
        {"Speaker":{"device_minorType":"Speaker"}},
        {"Keyboard":{"device_minorType":"Keyboard","device_batteryLevelMain":"80%"}}
      ],
      "device_not_connected":[
        {"Old Headset":{"device_minorType":"Headset","device_batteryLevelMain":"10%"}}
      ]
    }]}
    """

    @Test func onlyConnectedDevicesWithTheirBatteries() {
        let devices = BluetoothParser.connectedDevices(json: utf8(json))
        #expect(devices.map(\.name) == ["Jane's AirPods", "Magic Mouse", "Speaker", "Keyboard"])
        #expect(devices[0].batteries == [
            BatteryReading(label: "L", percent: 100),
            BatteryReading(label: "R", percent: 90),
            BatteryReading(label: "Case", percent: 75),
        ])
        #expect(devices[1].batteries == [BatteryReading(label: nil, percent: 42)])
        #expect(devices[2].batteries.isEmpty)
    }

    @Test func symbolsFollowTheKind() {
        let devices = BluetoothParser.connectedDevices(json: utf8(json))
        #expect(devices.map(\.symbol) == ["headphones", "computermouse", "hifispeaker", "keyboard"])
    }

    @Test func summaryText() {
        let devices = BluetoothParser.connectedDevices(json: utf8(json))
        #expect(devices[0].batterySummary == "L 100% · R 90% · Case 75%")
        #expect(devices[1].batterySummary == "42%")
        #expect(devices[2].batterySummary == nil)
    }

    @Test func nothingConnectedOrBadOutput() {
        let off = #"{"SPBluetoothDataType":[{"controller_properties":{}}]}"#
        #expect(BluetoothParser.connectedDevices(json: utf8(off)).isEmpty)
        #expect(BluetoothParser.connectedDevices(json: utf8("garbage")).isEmpty)
    }

    @Test func islandIsTallerForTheDeviceList() {
        #expect(IslandWidgetKind.cardHeight == 141)
        #expect(BluetoothParser.maxShown == 3)
    }
}
