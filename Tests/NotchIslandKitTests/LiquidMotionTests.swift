import SwiftUI
import Testing
@testable import NotchIslandKit

struct NotchBulgeTests {
    /// Below 0 and above 1 is where a spring overshoots.
    @Test(arguments: [-0.05, 0, 1, 1.05] as [CGFloat])
    func flatAtRestAndPastTheEnds(openness: CGFloat) {
        #expect(NotchBulgeCurve.bulge(openness: openness, depth: 16) == 0)
    }

    @Test func hangsByItsDepthHalfway() {
        #expect(NotchBulgeCurve.bulge(openness: 0.5, depth: 16) == 16)
        #expect(NotchBulgeCurve.bulge(openness: 0.5, depth: 0) == 0)
    }

    @Test(arguments: [0, 16] as [CGFloat])
    func onlyTheBottomEdgeOfTheShapeMoves(bulge: CGFloat) {
        // The narrow one leaves the least room between the corners.
        for rect in [CGRect(x: 0, y: 0, width: 600, height: 200), CGRect(x: 0, y: 0, width: 60, height: 60)] {
            let bounds = NotchShape(earRadius: 8, bottomRadius: 28, bulge: bulge).path(in: rect).boundingRect
            #expect(bounds.minX == rect.minX && bounds.maxX == rect.maxX && bounds.minY == rect.minY)
            #expect(abs(bounds.maxY - rect.maxY - bulge) < 0.01)
        }
    }
}

struct TabHumpTests {
    private let count = 9

    private func middle(of index: Int) -> CGFloat {
        TabBarLayout.leftEdge(of: index) + TabBarLayout.itemWidth / 2
    }

    private func hump(at index: Int) -> TabHump {
        let left = TabBarLayout.leftEdge(of: index)
        return TabHump(left: left, right: left + TabBarLayout.itemWidth)
    }

    /// The outer tabs too: the hump runs out before the end of the bar.
    @Test(arguments: [0, 4, 8])
    func atRestOnlyTheSelectedTabIsLifted(index: Int) {
        let hump = hump(at: index)
        for other in 0..<count {
            #expect(hump.rise(at: middle(of: other)) == (other == index ? TabBarLayout.humpHeight : 0))
        }
        #expect(hump.rise(at: 0) == 0)
        #expect(hump.rise(at: TabBarLayout.width(count: count)) == 0)
    }

    @Test func stretchedItIsLowerWithALevelTop() {
        let stretched = TabHump(left: hump(at: 2).left, right: hump(at: 5).right)
        let rise = stretched.rise(at: middle(of: 3))
        #expect(rise > 0 && rise < TabBarLayout.humpHeight)
        #expect(rise == stretched.rise(at: middle(of: 4)))
    }

    @Test func theBarFillsItsFrameUpToTheHump() {
        let rect = CGRect(x: 0, y: 0, width: TabBarLayout.width(count: count), height: NotchMetrics.tabBarHeight)
        let flat = TabBarShape(hump: nil).path(in: rect).boundingRect
        let humped = TabBarShape(hump: hump(at: 4)).path(in: rect).boundingRect
        #expect(abs(flat.minY - TabBarLayout.humpHeight) < 0.01)
        #expect(abs(humped.minY) < 0.1 && abs(humped.maxY - rect.maxY) < 0.01)
    }
}
