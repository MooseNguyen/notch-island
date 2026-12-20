import Foundation
import IOKit.pwr_mgt
import Observation

/// Prevents the display from sleeping while enabled.
@Observable
final class KeepAwake {
    private(set) var isOn = false
    @ObservationIgnored private var assertionID: IOPMAssertionID = 0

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
