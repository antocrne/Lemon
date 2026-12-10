import AppKit

/// Variantes de l'icône du Dock. Toutes reprennent la tranche de `scripts/make_icon.swift`,
/// seuls le fond et les tons de la tranche changent.
enum DockIconStyle: String, CaseIterable, Identifiable {
    /// L'icône du paquet : tranche sur carré vert feuille.
    case classic
    /// Fond papier crème, comme la fenêtre.
    case paper
    /// Fond encre, pour les Docs sombres.
    case ink
    /// Ton sur ton : tranche crème sur fond jus.
    case juice

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Feuille"
        case .paper: "Papier"
        case .ink: "Encre"
        case .juice: "Jus"
        }
    }

    fileprivate var palette: DockIconPalette {
        switch self {
        case .classic:
            DockIconPalette(base: 0x1E5E2C, top: 0x3C8F45, bottom: 0x174A22, halo: (0xFFF2A8, 0.35))
        case .paper:
            DockIconPalette(base: 0xE9DDB8, top: 0xFFFCF2, bottom: 0xF6ECCD, halo: (0xFFE27A, 0.45),
                            border: 0xE2D6B0, shadowAlpha: 0.22)
        case .ink:
            DockIconPalette(base: 0x14110A, top: 0x2C271A, bottom: 0x110E08, halo: (0xF2C230, 0.28))
        case .juice:
            DockIconPalette(base: 0xD9A600, top: 0xFFD23F, bottom: 0xE8B400, halo: (0xFFFFFF, 0.35),
                            rind: (0xFFFCF2, 0xFFF0C2), pith: 0xFFE27A,
                            pulp: [0xFFFCF2, 0xFFF6D6, 0xFFEDB0], leaf: (0x3C8F45, 0x2F6B2A),
                            sliceShadow: (0x7A5A00, 0.4))
        }
    }
}

private struct DockIconPalette {
    var base: UInt32
    var top: UInt32
    var bottom: UInt32
    var halo: (UInt32, CGFloat)
    var border: UInt32? = nil
    var shadowAlpha: CGFloat = 0.35
    var rind: (UInt32, UInt32) = (0xFFE25A, 0xF0B000)
    var rindBase: UInt32 = 0xF4BE00
    var pith: UInt32 = 0xFFF7D6
    var pulp: [UInt32] = [0xFFF6B0, 0xFFDD3C, 0xF9CB16]
    var leaf: (UInt32, UInt32) = (0xA9E07F, 0x5FAE48)
    var sliceShadow: (UInt32, CGFloat) = (0x0B2410, 0.55)
}

@MainActor
enum DockIcon {
    /// Applique le style à l'icône du Dock tant que Lemon est ouvert.
    /// L'icône du Finder et du Launchpad reste celle du paquet, pour ne pas toucher à la signature.
    static func apply(_ style: DockIconStyle) {
        NSApp?.applicationIconImage = style == .classic ? nil : image(style, size: 1024)
    }

    private static var cache: [String: NSImage] = [:]

    static func image(_ style: DockIconStyle, size: CGFloat) -> NSImage {
        let key = "\(style.rawValue)-\(size)"
        if let cached = cache[key] { return cached }
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            draw(ctx, size: rect.width, palette: style.palette)
            return true
        }
        cache[key] = image
        return image
    }

    private static func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }

    private static func gradient(_ colors: [UInt32], _ locations: [CGFloat]? = nil, alpha: CGFloat = 1) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                   colors: colors.map { color($0, alpha) } as CFArray, locations: locations)!
    }

    /// Même géométrie que `scripts/make_icon.swift` (canevas 1024, squircle de 824).
    private static func draw(_ ctx: CGContext, size: CGFloat, palette p: DockIconPalette) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let s = size / 1024
        ctx.scaleBy(x: s, y: s)

        // Fond
        let box = CGRect(x: 100, y: 100, width: 824, height: 824)
        let bgPath = CGPath(roundedRect: box, cornerWidth: 186, cornerHeight: 186, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: color(0x000000, p.shadowAlpha))
        ctx.addPath(bgPath); ctx.setFillColor(color(p.base)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(bgPath); ctx.clip()
        ctx.drawLinearGradient(gradient([p.top, p.bottom]), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
        let halo = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [color(p.halo.0, p.halo.1), color(p.halo.0, 0)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(halo, startCenter: CGPoint(x: 500, y: 520), startRadius: 0,
                               endCenter: CGPoint(x: 500, y: 520), endRadius: 420, options: [])
        ctx.restoreGState()
        if let border = p.border {
            ctx.addPath(CGPath(roundedRect: box.insetBy(dx: 2, dy: 2), cornerWidth: 184, cornerHeight: 184, transform: nil))
            ctx.setStrokeColor(color(border)); ctx.setLineWidth(4); ctx.strokePath()
        }

        let c = CGPoint(x: 500, y: 492)
        let R: CGFloat = 292
        let disc = CGRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R)

        // Écorce
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 26, color: color(p.sliceShadow.0, p.sliceShadow.1))
        ctx.addEllipse(in: disc); ctx.setFillColor(color(p.rindBase)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addEllipse(in: disc); ctx.clip()
        ctx.drawLinearGradient(gradient([p.rind.0, p.rind.1]), start: CGPoint(x: c.x, y: c.y + R), end: CGPoint(x: c.x, y: c.y - R), options: [])
        ctx.restoreGState()

        // Ziste
        let pithR = R * 0.9
        ctx.addEllipse(in: CGRect(x: c.x - pithR, y: c.y - pithR, width: 2 * pithR, height: 2 * pithR))
        ctx.setFillColor(color(p.pith)); ctx.fillPath()

        // Quartiers
        let segments = 10
        let rOut = R * 0.82, rIn = R * 0.1
        let wedges = CGMutablePath()
        for i in 0..<segments {
            let a0 = CGFloat.pi / 2 - CGFloat(i) * 2 * .pi / CGFloat(segments)
            let a1 = a0 - 2 * .pi / CGFloat(segments)
            let w = CGMutablePath()
            w.addArc(center: c, radius: rOut, startAngle: a0, endAngle: a1, clockwise: true)
            w.addArc(center: c, radius: rIn, startAngle: a1, endAngle: a0, clockwise: false)
            w.closeSubpath()
            wedges.addPath(w)
        }
        ctx.saveGState()
        ctx.addPath(wedges); ctx.clip()
        ctx.drawRadialGradient(gradient(p.pulp, [0, 0.55, 1]), startCenter: c, startRadius: 0, endCenter: c, endRadius: rOut, options: [])
        ctx.restoreGState()
        ctx.addPath(wedges)
        ctx.setStrokeColor(color(p.pith)); ctx.setLineWidth(20); ctx.setLineJoin(.round); ctx.strokePath()
        ctx.addEllipse(in: CGRect(x: c.x - 22, y: c.y - 22, width: 44, height: 44))
        ctx.setFillColor(color(p.pith)); ctx.fillPath()

        // Reflet
        let gloss = CGMutablePath()
        gloss.addArc(center: c, radius: R * 0.97, startAngle: .pi * 0.62, endAngle: .pi * 0.9, clockwise: false)
        ctx.addPath(gloss)
        ctx.setStrokeColor(color(0xFFFFFF, 0.55)); ctx.setLineWidth(12); ctx.setLineCap(.round); ctx.strokePath()

        // Feuille
        ctx.saveGState()
        ctx.translateBy(x: c.x + R * 0.78, y: c.y + R * 0.8)
        ctx.rotate(by: -0.6)
        let leaf = CGMutablePath()
        leaf.move(to: CGPoint(x: -90, y: 0))
        leaf.addQuadCurve(to: CGPoint(x: 110, y: 0), control: CGPoint(x: 10, y: 88))
        leaf.addQuadCurve(to: CGPoint(x: -90, y: 0), control: CGPoint(x: 10, y: -88))
        ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: color(p.sliceShadow.0, p.sliceShadow.1 * 0.9))
        ctx.addPath(leaf); ctx.setFillColor(color(p.leaf.1)); ctx.fillPath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.addPath(leaf); ctx.clip()
        ctx.drawLinearGradient(gradient([p.leaf.0, p.leaf.1]), start: CGPoint(x: 0, y: 60), end: CGPoint(x: 0, y: -60), options: [])
        ctx.move(to: CGPoint(x: -80, y: 0)); ctx.addLine(to: CGPoint(x: 100, y: 0))
        ctx.setStrokeColor(color(0x3E8A33, 0.8)); ctx.setLineWidth(7); ctx.setLineCap(.round); ctx.strokePath()
        ctx.restoreGState()
    }
}
