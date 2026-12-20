import CoreAudio
import Foundation
import Observation

struct AudioDevice: Identifiable, Equatable {
    let id: AudioObjectID
    let name: String
}

/// Lists audio output devices and switches the default one.
@Observable
final class AudioOutputService {
    private(set) var devices: [AudioDevice] = []
    private(set) var currentID: AudioObjectID?

    private static var devicesAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private static var defaultOutputAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    @ObservationIgnored private lazy var listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
    private let system = AudioObjectID(kAudioObjectSystemObject)

    func start() {
        AudioObjectAddPropertyListenerBlock(system, &Self.devicesAddress, .main, listener)
        AudioObjectAddPropertyListenerBlock(system, &Self.defaultOutputAddress, .main, listener)
        refresh()
    }

    var currentName: String? { devices.first { $0.id == currentID }?.name }

    func select(_ device: AudioDevice) {
        var id = device.id
        let status = AudioObjectSetPropertyData(system, &Self.defaultOutputAddress, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id)
        if status == noErr { currentID = device.id }
    }

    private func refresh() {
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &Self.devicesAddress, 0, nil, &size) == noErr else { return }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &Self.devicesAddress, 0, nil, &size, &ids) == noErr else { return }
        devices = ids.filter(Self.hasOutput).compactMap { id in Self.name(of: id).map { AudioDevice(id: id, name: $0) } }

        var current = AudioObjectID(0)
        var currentSize = UInt32(MemoryLayout<AudioObjectID>.size)
        if AudioObjectGetPropertyData(system, &Self.defaultOutputAddress, 0, nil, &currentSize, &current) == noErr {
            currentID = current
        }
    }

    private static func hasOutput(_ id: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func name(of id: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr,
              let value = name?.takeRetainedValue() else { return nil }
        return value as String
    }
}
