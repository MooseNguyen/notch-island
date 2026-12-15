import CoreGraphics
import Testing
@testable import NotchIslandKit

struct ExternalDisplayTests {
    let screen = CGRect(x: 0, y: 0, width: 2560, height: 1440)

    @Test func fakeNotchMatchesTheMenuBar() {
        let size = NotchMetrics.notchSize(screenFrame: screen, safeAreaTop: 0, auxLeft: nil, auxRight: nil, menuBarHeight: 24)
        #expect(size.height == 24)
        #expect(size.width == NotchMetrics.fakeNotchWidth)
    }

    @Test func hiddenMenuBarFallsBackToTheDefaultHeight() {
        let size = NotchMetrics.notchSize(screenFrame: screen, safeAreaTop: 0, auxLeft: nil, auxRight: nil, menuBarHeight: 0)
        #expect(size.height == NotchMetrics.fakeNotchHeight)
    }

    @Test func prefersTheNotchedDisplayElseThePrimaryOne() {
        #expect(NotchMetrics.targetScreenIndex(safeAreaTops: [0, 32]) == 1)
        #expect(NotchMetrics.targetScreenIndex(safeAreaTops: [0, 0]) == 0)
        #expect(NotchMetrics.targetScreenIndex(safeAreaTops: []) == nil)
    }
}
