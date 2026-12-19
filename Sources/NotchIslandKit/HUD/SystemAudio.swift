import AudioToolbox
import CoreAudio

/// Volume and mute of the default output device, with change callbacks and setters.
final class SystemAudio {
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var onChange: (() -> Void)?
    private let queue = DispatchQueue.main

    private static var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    private static var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    private static var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )

    private lazy var deviceListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.attachToDefaultDevice()
        self?.onChange?()
    }
    private lazy var levelListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.onChange?()
    }

    func start(onChange: @escaping () -> Void) {
        self.onChange = onChange
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.defaultDeviceAddress, queue, deviceListener)
        attachToDefaultDevice()
    }

    var volume: Float? {
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        let status = AudioObjectGetPropertyData(device, &Self.volumeAddress, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    var isMuted: Bool {
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(device, &Self.muteAddress, 0, nil, &size, &value)
        return status == noErr && value != 0
    }

    /// False when the device has no volume of its own (most HDMI and some USB outputs).
    func setVolume(_ level: Float) -> Bool {
        set(&Self.volumeAddress, to: Float32(level))
    }

    /// False when the device can't be muted.
    func setMuted(_ muted: Bool) -> Bool {
        set(&Self.muteAddress, to: UInt32(muted ? 1 : 0))
    }

    private func set<Value: BitwiseCopyable>(_ address: inout AudioObjectPropertyAddress, to value: Value) -> Bool {
        var settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return false }
        var value = value
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value) == noErr
    }

    /// Re-attaches level listeners when the default output changes (e.g. AirPods connect).
    private func attachToDefaultDevice() {
        if device != kAudioObjectUnknown {
            AudioObjectRemovePropertyListenerBlock(device, &Self.volumeAddress, queue, levelListener)
            AudioObjectRemovePropertyListenerBlock(device, &Self.muteAddress, queue, levelListener)
        }
        var newDevice = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &Self.defaultDeviceAddress, 0, nil, &size, &newDevice) == noErr else {
            device = AudioObjectID(kAudioObjectUnknown)
            return
        }
        device = newDevice
        AudioObjectAddPropertyListenerBlock(device, &Self.volumeAddress, queue, levelListener)
        AudioObjectAddPropertyListenerBlock(device, &Self.muteAddress, queue, levelListener)
    }
}
