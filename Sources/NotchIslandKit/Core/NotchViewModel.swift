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
    /// Mirrors the HUD service; a volume or brightness change takes the eyes' place.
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

    /// The face's answer to something just done in the open notch; clears itself.
    private(set) var reaction: FaceReaction?
    @ObservationIgnored private var reactionEnd: DispatchWorkItem?

    func react(_ reaction: FaceReaction) {
        if let current = self.reaction, current.isAnswer, !reaction.isAnswer { return }
        reactionEnd?.cancel()
        self.reaction = reaction
        let end = DispatchWorkItem { [weak self] in self?.reaction = nil }
        reactionEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + reaction.seconds, execute: end)
    }

    func clearReaction() {
        reactionEnd?.cancel()
        reaction = nil
    }

    var contentSize: CGSize {
        NotchMetrics.contentSize(for: selectedTab, jsonExpanded: jsonExpanded, screenWidth: screenWidth)
    }

    var earRadius: CGFloat { isOpen ? NotchMetrics.openEarRadius : NotchMetrics.closedEarRadius }

    /// Size of the black notch shape, including the ears that flare into the menu bar.
    var shapeSize: CGSize {
        if isOpen {
            return CGSize(
                width: contentSize.width + 2 * earRadius,
                height: NotchMetrics.openHeight(notchHeight: notchSize.height, contentHeight: contentSize.height)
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
