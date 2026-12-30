import CoreGraphics
import Testing
@testable import NotchIslandKit

struct NotchMetricsTests {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test func fakeNotchWhenNoSafeArea() {
        let size = NotchMetrics.notchSize(screenFrame: screen, safeAreaTop: 0, auxLeft: nil, auxRight: nil)
        #expect(size == CGSize(width: 190, height: 32))
    }

    @Test func hardwareNotchFromAuxAreas() {
        let left = CGRect(x: 0, y: 950, width: 660, height: 32)
        let right = CGRect(x: 852, y: 950, width: 660, height: 32)
        let size = NotchMetrics.notchSize(screenFrame: screen, safeAreaTop: 32, auxLeft: left, auxRight: right)
        #expect(size == CGSize(width: 192, height: 32))
    }

    @Test func frameCentredOnScreen() {
        let offset = CGRect(x: 1512, y: -200, width: 1920, height: 1080)
        let frame = NotchMetrics.panelFrame(screenFrame: offset, contentSize: CGSize(width: 640, height: 200))
        #expect(frame.midX == offset.midX)
        #expect(frame.maxY == offset.maxY)
        #expect(frame.size == CGSize(width: 640, height: 200))
    }

    @Test func openNotchWithItsEarsFitsASmallScreen() {
        let width = NotchMetrics.contentSize(for: .island, jsonExpanded: false, screenWidth: 1000).width
        #expect(width + 2 * NotchMetrics.openEarRadius < 1000)
    }
}
