import CoreAudio
import CoreMediaIO
import Foundation

/// Reads whether capture devices are in use and reports when that may have changed.
protocol DeviceUseSource: AnyObject {
    func cameraRunning() -> Bool
    /// Process IDs with an active audio input stream.
    func processesRecordingAudio() -> [Int32]
    /// `handler` runs on the main thread, possibly several times for one change.
    func observeChanges(_ handler: @escaping () -> Void)
}

/// Shows "Camera on" or "Mic on" on the notch while another app uses the camera or records
/// sound, like the privacy dots on iPhone. The Mirror card's own camera is left out.
final class DeviceUseService {
    private let source: DeviceUseSource
    private let activities: LiveActivityCenter
    private let ownPID: Int32
    private let ownCameraActive: () -> Bool
    private var pendingRefresh: DispatchWorkItem?

    /// Changes come in bursts (a call opens the camera and the microphone); they're read once.
    static let settleDelay: TimeInterval = 0.3

    init(source: DeviceUseSource = CoreDeviceUse(), activities: LiveActivityCenter,
         ownPID: Int32 = ProcessInfo.processInfo.processIdentifier, ownCameraActive: @escaping () -> Bool) {
        self.source = source
        self.activities = activities
        self.ownPID = ownPID
        self.ownCameraActive = ownCameraActive
    }

    func start() {
        source.observeChanges { [weak self] in self?.scheduleRefresh() }
        refresh()
    }

    /// Reads again after the burst of changes has settled.
    func scheduleRefresh() {
        pendingRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        pendingRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay, execute: work)
    }

    func refresh() {
        show(.camera, source.cameraRunning() && !ownCameraActive())
        show(.microphone, source.processesRecordingAudio().contains { $0 != ownPID })
    }

    private func show(_ device: DeviceUse, _ inUse: Bool) {
        if inUse {
            activities.post(.inUse(device))
        } else {
            activities.clear(kindOf: .inUse(device))
        }
    }
}

/// CoreMediaIO for cameras, CoreAudio process objects for recording. Listeners on the
/// device and process lists keep per-object listeners in step as things come and go.
final class CoreDeviceUse: DeviceUseSource {
    private var handler: (() -> Void)?
    private var cameraListeners: [CMIOObjectID: CMIOObjectPropertyListenerBlock] = [:]
    private var processListeners: [AudioObjectID: AudioObjectPropertyListenerBlock] = [:]

    func cameraRunning() -> Bool {
        cameras().contains { camera in
            var address = Self.cmioAddress(kCMIODevicePropertyDeviceIsRunningSomewhere)
            var running: UInt32 = 0
            var used: UInt32 = 0
            let status = CMIOObjectGetPropertyData(camera, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &running)
            return status == noErr && running != 0
        }
    }

    func processesRecordingAudio() -> [Int32] {
        audioProcesses().compactMap { process in
            guard Self.uint32(process, kAudioProcessPropertyIsRunningInput) == 1 else { return nil }
            var address = Self.audioAddress(kAudioProcessPropertyPID)
            var pid: pid_t = 0
            var size = UInt32(MemoryLayout<pid_t>.size)
            return AudioObjectGetPropertyData(process, &address, 0, nil, &size, &pid) == noErr ? pid : nil
        }
    }

    func observeChanges(_ handler: @escaping () -> Void) {
        self.handler = handler
        var cameraList = Self.cmioAddress(kCMIOHardwarePropertyDevices)
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &cameraList, .main) { [weak self] _, _ in
            self?.listenToCameras()
            self?.handler?()
        }
        var processList = Self.audioAddress(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &processList, .main) { [weak self] _, _ in
            self?.listenToProcesses()
            self?.handler?()
        }
        listenToCameras()
        listenToProcesses()
    }

    // MARK: - Per-object listeners

    private func listenToCameras() {
        let current = Set(cameras())
        for (camera, block) in cameraListeners where !current.contains(camera) {
            var address = Self.cmioAddress(kCMIODevicePropertyDeviceIsRunningSomewhere)
            CMIOObjectRemovePropertyListenerBlock(camera, &address, .main, block)
            cameraListeners[camera] = nil
        }
        for camera in current where cameraListeners[camera] == nil {
            let block: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in self?.handler?() }
            var address = Self.cmioAddress(kCMIODevicePropertyDeviceIsRunningSomewhere)
            if CMIOObjectAddPropertyListenerBlock(camera, &address, .main, block) == noErr {
                cameraListeners[camera] = block
            }
        }
    }

    private func listenToProcesses() {
        let current = Set(audioProcesses())
        for (process, block) in processListeners where !current.contains(process) {
            var address = Self.audioAddress(kAudioProcessPropertyIsRunningInput)
            AudioObjectRemovePropertyListenerBlock(process, &address, .main, block)
            processListeners[process] = nil
        }
        for process in current where processListeners[process] == nil {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.handler?() }
            var address = Self.audioAddress(kAudioProcessPropertyIsRunningInput)
            if AudioObjectAddPropertyListenerBlock(process, &address, .main, block) == noErr {
                processListeners[process] = block
            }
        }
    }

    // MARK: - Lists

    private func cameras() -> [CMIOObjectID] {
        var address = Self.cmioAddress(kCMIOHardwarePropertyDevices)
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    private func audioProcesses() -> [AudioObjectID] {
        var address = Self.audioAddress(kAudioHardwarePropertyProcessObjectList)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    // MARK: - Helpers

    private static func uint32(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = audioAddress(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func audioAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func cmioAddress(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
    }
}
