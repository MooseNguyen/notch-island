import CoreGraphics
import Foundation
import Observation

/// UI state of the notch, shared by the window controller and the SwiftUI views.
@Observable
final class NotchViewModel {
    var isOpen = false
    /// Keeps the open notch from closing on hover-out or an outside click.
    var isLocked = false
    var selectedTab: DockTab = .island
    /// The Tools tab is showing its full-size JSON editor.
    var jsonExpanded = false
    /// Mirrors the "eyes" setting; the closed notch grows an eye band when on.
    var eyesEnabled = true
    /// Mirrors the HUD service; the notch grows a strip while a volume or brightness change shows.
    var hudVisible = false
    var notchSize = CGSize(width: NotchMetrics.fakeNotchWidth, height: NotchMetrics.fakeNotchHeight)
    var screenFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)
    var screenWidth: CGFloat { screenFrame.width }
    /// Width of each wing beside the closed notch, reported by the closed view.
    var closedWingWidth: CGFloat = 0
    /// Where the eyes look. Set only when it changes, so the face redraws only then.
    private(set) var gaze = EyeGaze.ahead
    /// The second the pointer last moved in; changes at most once a second (the face's idle clock).
    private(set) var pointerSecond = 0

    var contentSize: CGSize {
        NotchMetrics.contentSize(for: selectedTab, jsonExpanded: jsonExpanded, screenWidth: screenWidth)
    }

    /// Size of the black notch shape, including the ears that flare into the menu bar.
    func shapeSize(earRadius: CGFloat) -> CGSize {
        if isOpen {
            return CGSize(
                width: contentSize.width + 2 * earRadius,
                height: NotchMetrics.openHeight(notchHeight: notchSize.height, contentHeight: contentSize.height, hudVisible: hudVisible)
            )
        }
        return CGSize(
            width: notchSize.width + 2 * (closedWingWidth + earRadius),
            height: NotchMetrics.closedHeight(notchHeight: notchSize.height, eyesEnabled: eyesEnabled, hudVisible: hudVisible)
        )
    }

    /// Called for every pointer move anywhere on screen: only real changes reach the views.
    func trackPointer(_ point: CGPoint, time: TimeInterval) {
        let gaze = EyeGaze(pointer: point, screen: screenFrame, notchHeight: notchSize.height)
        if gaze != self.gaze { self.gaze = gaze }
        let second = Int(time)
        if second != pointerSecond { pointerSecond = second }
    }

    func select(_ tab: DockTab) {
        selectedTab = tab
    }

    func cycleTab(by step: Int, within tabs: [DockTab]) {
        selectedTab = DockTab.cycle(from: selectedTab, by: step, within: tabs)
    }
}
