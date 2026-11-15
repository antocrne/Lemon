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

/// Jauge signature de Lemon : une tranche de citron dont les quartiers se remplissent.
struct SliceGauge: View {
    var progress: Double
    var tint: Color = Citrus.lemon
    var segments: Int = 10
    var spinning: Bool = false
    var showsRind: Bool = true

    var body: some View {
        // TimelineView se met en pause dès que `spinning` repasse à false : aucun redessin en tâche de fond.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !spinning)) { context in
            let angle = spinning ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) / 5 * 360 : 0
            GeometryReader { geo in
                let s = min(geo.size.width, geo.size.height)
                let separator = max(1.5, s * 0.022)
                ZStack {
                    if showsRind {
                        Circle().fill(LinearGradient(colors: [Citrus.lemon, Citrus.rind], startPoint: .top, endPoint: .bottom))
                        Circle().fill(Citrus.pith).padding(s * 0.05)
                    } else {
                        Circle().fill(Citrus.pith)
                    }
                    ZStack {
                        WedgesShape(segments: segments, progress: 1).fill(tint.opacity(0.2))
                        WedgesShape(segments: segments, progress: progress)
                            .fill(RadialGradient(colors: [tint.opacity(0.65), tint], center: .center, startRadius: 0, endRadius: s * 0.45))
                        WedgesShape(segments: segments, progress: 1)
                            .stroke(Citrus.pith, style: StrokeStyle(lineWidth: separator, lineJoin: .round))
                    }
                    .padding(s * (showsRind ? 0.085 : 0.04))
                    .rotationEffect(.degrees(angle))
                    Circle().fill(Citrus.pith).frame(width: s * 0.09, height: s * 0.09)
                }
                .frame(width: s, height: s)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.spring(response: 0.9, dampingFraction: 0.85), value: progress)
        .accessibilityElement()
        .accessibilityValue(Fmt.percent(progress))
    }
}

/// Petit anneau de quartiers pour les tuiles compactes (barre des menus, moniteur).
struct MiniSlice: View {
    var value: Double
    var tint: Color
    var size: CGFloat = 34

    var body: some View {
        SliceGauge(progress: value, tint: tint, segments: 8, showsRind: false)
            .frame(width: size, height: size)
    }
}
