import SwiftUI

/// The one shape every eye and mouth is drawn with: a round-ended line that can bend. With no
/// width it is an oval dot (an open eye). Since an expression is only other numbers, one eases
/// into the next (an open eye spreads into `^`) instead of being swapped for it.
struct FaceLine: Shape, Equatable {
    /// Half the distance between the two ends.
    var halfWidth: CGFloat
    /// Height of the ends and of the middle, from the shape's centre; y points down.
    var ends: CGFloat
    var middle: CGFloat
    var thickness: CGFloat

    static func flat(width: CGFloat, thickness: CGFloat = 1.2) -> FaceLine {
        FaceLine(halfWidth: (width - thickness) / 2, ends: 0, middle: 0, thickness: thickness)
    }

    static func oval(width: CGFloat, height: CGFloat) -> FaceLine {
        let reach = (height - width) / 2
        return FaceLine(halfWidth: 0, ends: reach, middle: -reach, thickness: width)
    }

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(halfWidth, ends), AnimatablePair(middle, thickness)) }
        set {
            halfWidth = newValue.first.first
            ends = newValue.first.second
            middle = newValue.second.first
            thickness = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var line = Path()
        // Short segments with round joins: a real curve would lose its round tip when folded
        // onto itself, as it is in an open eye.
        let segments = 12
        // Outlined large and shrunk back: at a few points across, round ends come out angular.
        let zoom: CGFloat = 20
        for step in 0...segments {
            let t = CGFloat(step) / CGFloat(segments) * 2 - 1
            let point = CGPoint(x: t * halfWidth * zoom, y: (middle + (ends - middle) * t * t) * zoom)
            step == 0 ? line.move(to: point) : line.addLine(to: point)
        }
        return line.strokedPath(StrokeStyle(lineWidth: max(thickness, 0.1) * zoom, lineCap: .round, lineJoin: .round))
            .applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: 1 / zoom, y: 1 / zoom))
    }
}

extension FaceMood {
    /// - Parameter side: -1 for the left eye, 1 for the right one.
    func eye(side: CGFloat) -> FaceLine {
        let open = FaceLine.oval(width: EyeGaze.eyeSize.width, height: EyeGaze.eyeSize.height)
        let arch = FaceLine(halfWidth: 1.8, ends: 0.9, middle: -1, thickness: 1.2)
        switch self {
        case .happy, .celebrating, .charged: return arch
        case .wink: return side > 0 ? arch : open
        case .squinting: return side > 0 ? .flat(width: 3.8) : open
        case .sleepy: return .flat(width: 3.8, thickness: 1.1)
        case .determined, .upset: return .flat(width: 3.8, thickness: 1.4)
        // A heavy lid: low and half as tall.
        case .tired: return FaceLine(halfWidth: 0.5, ends: 1, middle: 1, thickness: 2.3)
        case .surprised: return .oval(width: 3.3, height: 5.3)
        case .alert: return .oval(width: 3.8, height: 5.7)
        case .neutral, .grooving, .waiting, .refusing, .eating: return open
        }
    }

    /// Degrees: a frown of effort leans inward, a sad look outward.
    func eyeTilt(side: CGFloat) -> Double {
        switch self {
        case .determined: return side * -20
        case .upset: return side * 20
        default: return 0
        }
    }

    var mouth: FaceLine {
        switch self {
        case .neutral: return .flat(width: 4.6)
        case .sleepy, .determined, .waiting, .squinting: return .flat(width: 3)
        case .happy, .wink, .charged, .grooving: return FaceLine(halfWidth: 2, ends: -0.6, middle: 0.6, thickness: 1.2)
        case .celebrating: return FaceLine(halfWidth: 1.8, ends: -0.6, middle: 0.6, thickness: 2)
        case .tired, .upset, .refusing: return FaceLine(halfWidth: 1.8, ends: 0.6, middle: -0.6, thickness: 1.2)
        case .surprised, .alert: return .oval(width: 2.3, height: 2.6)
        case .eating: return .oval(width: 3.4, height: 3.6)
        }
    }
}
