import SwiftUI

/// Draws the signature macOS Dynamic Island / Notch shape:
/// - When attached to the top bezel: smooth cubic-Bezier concave "ears" flaring out at the top edge
///   and continuous rounded bottom corners.
/// - When floating: a smooth continuous-corner capsule/rounded rectangle.
struct NotchShape: Shape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat
    var isFloating: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        if isFloating {
            return Path(roundedRect: rect, cornerRadius: bottomCornerRadius, style: .continuous)
        }

        var path = Path()
        let topR = min(topCornerRadius, rect.height * 0.45, rect.width * 0.22)
        let botR = min(bottomCornerRadius, rect.height * 0.5, (rect.width - topR * 2) * 0.5)

        // Top-left outer flare
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Smooth cubic concave top-left ear
        path.addCurve(
            to: CGPoint(x: rect.minX + topR, y: rect.minY + topR),
            control1: CGPoint(x: rect.minX + topR * 0.62, y: rect.minY),
            control2: CGPoint(x: rect.minX + topR, y: rect.minY + topR * 0.38)
        )

        // Left vertical edge
        path.addLine(to: CGPoint(x: rect.minX + topR, y: rect.maxY - botR))

        // Continuous bottom-left corner
        path.addCurve(
            to: CGPoint(x: rect.minX + topR + botR, y: rect.maxY),
            control1: CGPoint(x: rect.minX + topR, y: rect.maxY - botR * 0.42),
            control2: CGPoint(x: rect.minX + topR + botR * 0.42, y: rect.maxY)
        )

        // Bottom horizontal edge
        path.addLine(to: CGPoint(x: rect.maxX - topR - botR, y: rect.maxY))

        // Continuous bottom-right corner
        path.addCurve(
            to: CGPoint(x: rect.maxX - topR, y: rect.maxY - botR),
            control1: CGPoint(x: rect.maxX - topR - botR * 0.42, y: rect.maxY),
            control2: CGPoint(x: rect.maxX - topR, y: rect.maxY - botR * 0.42)
        )

        // Right vertical edge
        path.addLine(to: CGPoint(x: rect.maxX - topR, y: rect.minY + topR))

        // Smooth cubic concave top-right ear
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control1: CGPoint(x: rect.maxX - topR, y: rect.minY + topR * 0.38),
            control2: CGPoint(x: rect.maxX - topR * 0.62, y: rect.minY)
        )

        path.closeSubpath()
        return path
    }
}
