import Testing
@testable import NotchIslandKit

/// Stands in for CoreAudio: devices by ID, with or without a mute control.
final class FakeMicrophones: MicrophoneControl {
    var defaultDevice: UInt32? = 1
    var mutable: Set<UInt32> = [1, 2]
    var muted: Set<UInt32> = []
    var changeHandler: (() -> Void)?

    func defaultInputDevice() -> UInt32? { defaultDevice }
    func canMute(_ device: UInt32) -> Bool { mutable.contains(device) }
    func isMuted(_ device: UInt32) -> Bool { muted.contains(device) }
    func setMuted(_ device: UInt32, _ mute: Bool) -> Bool {
        guard mutable.contains(device) else { return false }
        if mute { muted.insert(device) } else { muted.remove(device) }
        return true
    }
    func observeChanges(_ handler: @escaping () -> Void) { changeHandler = handler }
}

struct MicrophoneServiceTests {
    func make() -> (MicrophoneService, FakeMicrophones, LiveActivityCenter) {
        let mics = FakeMicrophones()
        let activities = LiveActivityCenter()
        let service = MicrophoneService(control: mics, activities: activities)
        service.start()
        return (service, mics, activities)
    }

    @Test func toggleMutesAndUnmutes() {
        let (service, mics, activities) = make()
        service.toggle()
        #expect(mics.muted == [1])
        #expect(service.isMuted)
        #expect(activities.current == .microphone(.muted))
        service.toggle()
        #expect(mics.muted.isEmpty)
        #expect(!service.isMuted)
        #expect(activities.current == nil)
    }

    @Test func aMicWithoutMuteSaysSo() {
        let (service, mics, activities) = make()
        mics.mutable = []
        service.toggle()
        #expect(mics.muted.isEmpty)
        #expect(!service.isMuted)
        #expect(activities.current == .microphone(.cannotMute))
    }

    @Test func noInputDevice() {
        let (service, mics, activities) = make()
        mics.defaultDevice = nil
        service.toggle()
        #expect(activities.current == .microphone(.cannotMute))
    }

    @Test func followsChangesMadeElsewhere() {
        let (service, mics, activities) = make()
        mics.muted = [1]
        mics.changeHandler?()
        #expect(service.isMuted)
        #expect(activities.current == .microphone(.muted))
        // Switching to an unmuted mic clears the warning.
        mics.defaultDevice = 2
        mics.changeHandler?()
        #expect(!service.isMuted)
        #expect(activities.current == nil)
    }

    @Test func quittingUnmutesOnlyWhatWeMuted() {
        let (service, mics, _) = make()
        service.toggle()
        mics.defaultDevice = 2
        mics.changeHandler?()
        service.restoreOnQuit()
        #expect(mics.muted.isEmpty)
    }

    @Test func quittingLeavesAMicMutedElsewhereAlone() {
        let (service, mics, _) = make()
        mics.muted = [1]
        mics.changeHandler?()
        service.restoreOnQuit()
        #expect(mics.muted == [1])
    }

    @Test func unmutingByHandForgetsIt() {
        let (service, mics, _) = make()
        service.toggle()
        mics.muted = []
        mics.changeHandler?()
        mics.muted = [1]  // muted again in System Settings
        mics.changeHandler?()
        service.restoreOnQuit()
        #expect(mics.muted == [1])
    }
}

struct MicrophoneActivityTests {
    @Test func mutedStaysBelowAlertsAndAbovePower() {
        let muted = LiveActivity.microphone(.muted)
        #expect(LiveActivity.batteryAlert(.macFull).priority < muted.priority)
        #expect(LiveActivity.microphone(.cannotMute).priority < muted.priority)
        #expect(muted.priority < LiveActivity.power(charging: true, percent: 50).priority)
        #expect(muted.priority < LiveActivity.nowPlaying(isPlaying: true).priority)
        #expect(muted.isWide)
        #expect(LiveActivity.microphone(.cannotMute).isWide)
    }

    @Test func hotKeyLabels() {
        #expect(HotKey.label("⌃⌥M", available: true) == "⌃⌥M")
        #expect(HotKey.label("⌃⌥M", available: false) == "⌃⌥M (unavailable: used by another app)")
        #expect(HotKey.toggleLabel(available: false) == "⌃⌥N (unavailable: used by another app)")
    }
}
