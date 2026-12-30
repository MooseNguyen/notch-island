import CoreGraphics

/// Pure geometry for the notch panel. All values are in screen points.
enum NotchMetrics {
    static let fakeNotchWidth: CGFloat = 190
    static let fakeNotchHeight: CGFloat = 32
    /// Kept free beside the widest tab, open ears included.
    static let screenMargin: CGFloat = 60
    /// How far the top corners flare out along the screen edge.
    static let closedEarRadius: CGFloat = 8
    static let openEarRadius: CGFloat = 22
    /// Strip under the notch that holds the eyes; a volume or brightness change takes their place.
    static let eyeBandHeight: CGFloat = 15
    /// The volume or brightness strip needs more room than the face, for the moment it shows.
    static let hudBandHeight: CGFloat = 22
    /// Gap between the eyes and the tab bar when open.
    static let eyeSpacing: CGFloat = 4
    /// Row of tab icons between the eyes and the tab content, with room for the hump on top.
    static let tabBarHeight: CGFloat = 38
    /// Gap between the tab bar and the tab content.
    static let tabBarSpacing: CGFloat = 12
    /// Inset of tab content from the panel's sides.
    static let contentPadding: CGFloat = 14
    /// Largest content of any tab; the panel is sized for it once and never resizes.
    static let maxContentSize = CGSize(width: 1100, height: 330)

    /// Size of the hardware notch, or a fake one when the display has none.
    /// The notch is the gap between the two auxiliary top areas macOS reports.
    /// - Parameter menuBarHeight: on displays without a notch the fake one is as tall as the
    ///   menu bar, so it doesn't hang below it; 0 (hidden menu bar) uses `fakeNotchHeight`.
    static func notchSize(screenFrame: CGRect, safeAreaTop: CGFloat, auxLeft: CGRect?, auxRight: CGRect?, menuBarHeight: CGFloat = 0) -> CGSize {
        guard safeAreaTop > 0, let left = auxLeft, let right = auxRight else {
            return CGSize(width: fakeNotchWidth, height: menuBarHeight > 0 ? menuBarHeight : fakeNotchHeight)
        }
        let width = right.minX - left.maxX
        guard width > 0 else { return CGSize(width: fakeNotchWidth, height: safeAreaTop) }
        return CGSize(width: width, height: safeAreaTop)
    }

    /// The display to put the notch on: the first with a hardware notch, else the primary
    /// display (index 0, the one with the menu bar), never whichever happens to have focus.
    static func targetScreenIndex(safeAreaTops: [CGFloat]) -> Int? {
        guard !safeAreaTops.isEmpty else { return nil }
        return safeAreaTops.firstIndex { $0 > 0 } ?? 0
    }

    /// The displays that get a notch: all of them, or just the one `targetScreenIndex` picks.
    static func targetScreenIndices(safeAreaTops: [CGFloat], allDisplays: Bool) -> [Int] {
        if allDisplays { return Array(safeAreaTops.indices) }
        return targetScreenIndex(safeAreaTops: safeAreaTops).map { [$0] } ?? []
    }

    /// The display whose frame contains `point` (screen coordinates), for the hotkey.
    static func screenIndex(containing point: CGPoint, frames: [CGRect]) -> Int? {
        frames.firstIndex { $0.contains(point) }
    }

    /// Frame of a panel of `contentSize`, centred horizontally and pinned to the top edge.
    static func panelFrame(screenFrame: CGRect, contentSize: CGSize) -> CGRect {
        CGRect(
            x: screenFrame.midX - contentSize.width / 2,
            y: screenFrame.maxY - contentSize.height,
            width: contentSize.width,
            height: contentSize.height
        )
    }

    /// Size of a tab's content area (padding included), narrowed to fit small screens.
    static func contentSize(for tab: DockTab, jsonExpanded: Bool, screenWidth: CGFloat) -> CGSize {
        let size: CGSize
        switch tab {
        case .island: size = CGSize(width: 1000, height: 310)
        case .clipboard: size = CGSize(width: 900, height: 240)
        case .tray: size = CGSize(width: 900, height: 170)
        case .timer: size = CGSize(width: 860, height: 140)
        case .calendar: size = CGSize(width: 800, height: 230)
        case .music: size = CGSize(width: 860, height: 260)
        case .dev: size = CGSize(width: 1000, height: 330)
        case .agents: size = CGSize(width: 860, height: 260)
        case .tools: size = jsonExpanded ? maxContentSize : CGSize(width: 860, height: 190)
        }
        return CGSize(width: min(size.width, screenWidth - screenMargin), height: size.height)
    }

    /// Height of the open notch: header level with the notch, eye band, a gap, tab bar, a gap, then content.
    static func openHeight(notchHeight: CGFloat, contentHeight: CGFloat) -> CGFloat {
        notchHeight + eyeBandHeight + eyeSpacing + tabBarHeight + tabBarSpacing + contentHeight
    }

    /// Height of the closed notch; the eye band hangs below it when the eyes are on, or the
    /// taller level strip while a volume or brightness change shows.
    static func closedHeight(notchHeight: CGFloat, eyesEnabled: Bool, hudVisible: Bool) -> CGFloat {
        notchHeight + (hudVisible ? hudBandHeight : eyesEnabled ? eyeBandHeight : 0)
    }
}
