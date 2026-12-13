import Foundation
import IOKit.pwr_mgt

/// Prevents the display from sleeping while enabled.
final class KeepAwake: ObservableObject {
    @Published private(set) var isOn = false
    private var assertionID: IOPMAssertionID = 0

    func toggle() {
        isOn ? disable() : enable()
    }

    private func enable() {
        let status = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "NotchIsland Keep Awake" as CFString,
            &assertionID
        )
        isOn = status == kIOReturnSuccess
    }

    private func disable() {
        IOPMAssertionRelease(assertionID)
        assertionID = 0
        isOn = false
    }

    deinit {
        if isOn { IOPMAssertionRelease(assertionID) }
    }
}
