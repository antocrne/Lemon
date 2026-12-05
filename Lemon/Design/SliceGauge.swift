import SwiftUI

/// Quartiers d'une tranche de citron, remplis dans le sens horaire jusqu'à `progress`.
struct WedgesShape: Shape {
    var segments: Int = 10
    var progress: Double
    var innerRatio: CGFloat = 0.1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let rIn = r * innerRatio
        let per = 360.0 / Double(segments)
        let filled = 360.0 * min(max(progress, 0), 1)
        guard filled > 0.01 else { return path }
        for i in 0..<segments {
            let start = Double(i) * per
            guard start < filled else { break }
            let end = min(Double(i + 1) * per, filled)
            let a0 = Angle.degrees(start - 90), a1 = Angle.degrees(end - 90)
            path.move(to: CGPoint(x: c.x + rIn * cos(a0.radians), y: c.y + rIn * sin(a0.radians)))
            path.addArc(center: c, radius: r, startAngle: a0, endAngle: a1, clockwise: false)
            path.addArc(center: c, radius: rIn, startAngle: a1, endAngle: a0, clockwise: true)
            path.closeSubpath()
        }
        return path
    }
}
