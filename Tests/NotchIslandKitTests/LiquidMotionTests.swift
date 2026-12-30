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
