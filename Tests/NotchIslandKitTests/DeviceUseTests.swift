import Testing
@testable import NotchIslandKit

/// Stands in for CoreMediaIO and CoreAudio.
final class FakeDeviceUse: DeviceUseSource {
    var camera = false
    var recording: [Int32] = []
    private(set) var onChange: (() -> Void)?

    func cameraRunning() -> Bool { camera }
    func processesRecordingAudio() -> [Int32] { recording }
    func observeChanges(_ handler: @escaping () -> Void) { onChange = handler }
}

struct DeviceUseServiceTests {
    let source = FakeDeviceUse()
    let activities = LiveActivityCenter()
    static let ownPID: Int32 = 4242

    func service(ownCamera: @escaping () -> Bool = { false }) -> DeviceUseService {
        let service = DeviceUseService(source: source, activities: activities, ownPID: Self.ownPID, ownCameraActive: ownCamera)
        service.start()
        return service
    }

    @Test func nothingInUseShowsNothing() {
        _ = service()
        #expect(activities.current == nil)
    }

    @Test func anotherAppUsingTheCameraIsShown() {
        source.camera = true
        _ = service()
        #expect(activities.current == .inUse(.camera))
    }

    @Test func theMirrorCardItselfIsIgnored() {
        source.camera = true
        _ = service(ownCamera: { true })
        #expect(activities.current == nil)
    }

    @Test func anotherAppRecordingIsShown() {
        source.recording = [77]
        _ = service()
        #expect(activities.current == .inUse(.microphone))
    }

    @Test func thisAppRecordingIsIgnored() {
        source.recording = [Self.ownPID]
        _ = service()
        #expect(activities.current == nil)
    }

    @Test func theCameraOutranksTheMicrophone() {
        source.camera = true
        source.recording = [77]
        _ = service()
        #expect(activities.current == .inUse(.camera))
    }

    @Test func changesAreFollowed() {
        let devices = service()
        source.recording = [77]
        devices.refresh()
        #expect(activities.current == .inUse(.microphone))
        source.recording = []
        devices.refresh()
        #expect(activities.current == nil)
    }

    @Test func startListensForChanges() {
        _ = service()
        #expect(source.onChange != nil)
    }
}

struct DeviceUseActivityTests {
    @Test func staysBelowTheMutedMicrophoneAndAboveTheRest() {
        let camera = LiveActivity.inUse(.camera)
        let microphone = LiveActivity.inUse(.microphone)
        #expect(LiveActivity.microphone(.muted).priority < camera.priority)
        #expect(camera.priority < microphone.priority)
        #expect(microphone.priority < LiveActivity.power(charging: true, percent: 50).priority)
        #expect(microphone.priority < LiveActivity.nowPlaying(isPlaying: true).priority)
    }

    @Test func isWideWithoutAFaceReaction() {
        #expect(LiveActivity.inUse(.camera).isWide)
        #expect(FaceMood.resolve(isOpen: false, activity: .inUse(.camera), idleSeconds: 0) == .neutral)
    }
}
