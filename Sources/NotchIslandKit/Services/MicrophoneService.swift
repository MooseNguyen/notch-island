import AppKit
import CoreAudio
import Observation
import os

/// The default input device's mute switch. `CoreAudioMicrophones` is the real one; tests use
/// a fake.
protocol MicrophoneControl: AnyObject {
    func defaultInputDevice() -> UInt32?
    func canMute(_ device: UInt32) -> Bool
    func isMuted(_ device: UInt32) -> Bool
    /// False if the device refused.
    func setMuted(_ device: UInt32, _ mute: Bool) -> Bool
    /// Calls `handler` on the main thread when the default input device or its mute changes.
    func observeChanges(_ handler: @escaping () -> Void)
}

/// Mutes and unmutes the microphone for every app (⌃⌥M or the Mic button in Tools) and shows
/// "Mic off" in the notch while it is muted, whoever muted it. When the app quits it unmutes
/// the microphone it muted itself, so nobody is left muted without the warning.
@Observable
final class MicrophoneService {
    private(set) var isMuted = false

    private let control: MicrophoneControl
    private let activities: LiveActivityCenter
    /// The device this app muted, so quitting unmutes only that.
    @ObservationIgnored private var mutedByUs: UInt32?
    private let log = Logger(subsystem: "dev.notchisland.app", category: "microphone")

    init(control: MicrophoneControl = CoreAudioMicrophones(), activities: LiveActivityCenter) {
        self.control = control
        self.activities = activities
    }

    func start() {
        control.observeChanges { [weak self] in self?.refresh() }
        refresh()
    }

    func toggle() {
        guard let device = control.defaultInputDevice(), control.canMute(device) else {
            cannotMute()
            return
        }
        let mute = !control.isMuted(device)
        guard control.setMuted(device, mute) else {
            cannotMute()
            return
        }
        mutedByUs = mute ? device : nil
        refresh()
    }

    func restoreOnQuit() {
        guard let device = mutedByUs, control.isMuted(device) else { return }
        _ = control.setMuted(device, false)
        mutedByUs = nil
    }

    private func refresh() {
        let device = control.defaultInputDevice()
        isMuted = device.map(control.isMuted) ?? false
        if let mutedByUs, !control.isMuted(mutedByUs) {
            // Unmuted somewhere else: it's no longer ours to undo.
            self.mutedByUs = nil
        }
        if isMuted {
            activities.post(.microphone(.muted))
        } else {
            activities.clear(kindOf: .microphone(.muted))
        }
    }

    private func cannotMute() {
        NSSound.beep()
        log.notice("The current microphone can't be muted")
        activities.post(.microphone(.cannotMute), duration: MicNotice.cannotMuteSeconds)
    }
}

/// The real microphones, through CoreAudio. No permission is needed to read or flip the mute
/// switch (only to record audio).
final class CoreAudioMicrophones: MicrophoneControl {
    private var handler: (() -> Void)?
    private var observedDevice: AudioObjectID?

    private static var defaultInputAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultInputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    private static var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeInput,
        mElement: kAudioObjectPropertyElementMain
    )

    func defaultInputDevice() -> UInt32? {
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &Self.defaultInputAddress, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    func canMute(_ device: UInt32) -> Bool {
        var settable = DarwinBoolean(false)
        return AudioObjectHasProperty(device, &Self.muteAddress)
            && AudioObjectIsPropertySettable(device, &Self.muteAddress, &settable) == noErr
            && settable.boolValue
    }

    func isMuted(_ device: UInt32) -> Bool {
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectHasProperty(device, &Self.muteAddress),
              AudioObjectGetPropertyData(device, &Self.muteAddress, 0, nil, &size, &value) == noErr else { return false }
        return value != 0
    }

    func setMuted(_ device: UInt32, _ mute: Bool) -> Bool {
        var value: UInt32 = mute ? 1 : 0
        let status = AudioObjectSetPropertyData(device, &Self.muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        return status == noErr
    }

    func observeChanges(_ handler: @escaping () -> Void) {
        self.handler = handler
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.defaultInputAddress, .main) { [weak self] _, _ in
            self?.watchDefaultDevice()
            self?.handler?()
        }
        watchDefaultDevice()
    }

    /// Listens to the mute switch of the current default input device only.
    private func watchDefaultDevice() {
        let device = defaultInputDevice()
        guard device != observedDevice else { return }
        if let old = observedDevice {
            AudioObjectRemovePropertyListenerBlock(old, &Self.muteAddress, .main, muteListener)
        }
        observedDevice = device
        if let device, AudioObjectHasProperty(device, &Self.muteAddress) {
            AudioObjectAddPropertyListenerBlock(device, &Self.muteAddress, .main, muteListener)
        }
    }

    /// One block instance, so the same one can be removed later.
    private lazy var muteListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.handler?()
    }
}
