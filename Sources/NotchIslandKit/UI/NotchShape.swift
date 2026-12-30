import SwiftUI

/// The notch silhouette: flat top with small concave "ears" that blend into the
/// menu bar, straight sides, and rounded bottom corners.
struct NotchShape: Shape {
    var earRadius: CGFloat
    var bottomRadius: CGFloat
    /// False leaves out the top edge (along the screen edge), for drawing just the visible rim.
    var closed = true
    /// How far the bottom edge hangs below the shape, like a drop. Not in `animatableData`:
    /// `SteppedValue` moves it on a spring of its own.
    var bulge: CGFloat = 0

    /// Widest the bulge gets to each side of the middle; over the whole open notch it would be too shallow to see.
    static let maxBulgeHalfWidth: CGFloat = 180

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(earRadius, bottomRadius) }
        set {
            earRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let ear = min(earRadius, rect.width / 4)
        let bottom = min(bottomRadius, rect.height / 2, (rect.width - 2 * ear) / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
                          control: CGPoint(x: rect.minX + ear, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottom))
        path.addQuadCurve(to: CGPoint(x: rect.minX + ear + bottom, y: rect.maxY),
                          control: CGPoint(x: rect.minX + ear, y: rect.maxY))
        if bulge > 0 {
            let half = min(Self.maxBulgeHalfWidth, rect.width / 2 - ear - bottom)
            let lowest = CGPoint(x: rect.midX, y: rect.maxY + bulge)
            // Level at the lowest point and where it meets the edge, so there is no kink.
            path.addLine(to: CGPoint(x: rect.midX - half, y: rect.maxY))
            path.addCurve(to: lowest,
                          control1: CGPoint(x: rect.midX - half / 2, y: rect.maxY),
                          control2: CGPoint(x: rect.midX - half / 2, y: lowest.y))
            path.addCurve(to: CGPoint(x: rect.midX + half, y: rect.maxY),
                          control1: CGPoint(x: rect.midX + half / 2, y: lowest.y),
                          control2: CGPoint(x: rect.midX + half / 2, y: rect.maxY))
        }
        path.addLine(to: CGPoint(x: rect.maxX - ear - bottom, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottom),
                          control: CGPoint(x: rect.maxX - ear, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                          control: CGPoint(x: rect.maxX - ear, y: rect.minY))
        if closed { path.closeSubpath() }
        return path
    }
}

enum NotchBulgeCurve {
    /// None closed (0) or open (1), most halfway, so it turns around with the notch when that is
    /// interrupted. Flat outside 0...1, where a spring overshoots, instead of denting the edge inward.
    static func bulge(openness: CGFloat, depth: CGFloat) -> CGFloat {
        max(0, depth * 4 * openness * (1 - openness))
    }
}
