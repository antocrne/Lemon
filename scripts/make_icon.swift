// Génère l'icône de Lemon : une tranche de citron sur un carré vert feuille.
// Usage : swift scripts/make_icon.swift <dossier AppIcon.appiconset>
import AppKit

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func drawIcon(_ ctx: CGContext, size: CGFloat) {
    let s = size / 1024
    ctx.scaleBy(x: s, y: s)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!

    // Fond : squircle vert feuille
    let box = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bgPath = CGPath(roundedRect: box, cornerWidth: 186, cornerHeight: 186, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: color(0x000000, 0.35))
    ctx.addPath(bgPath); ctx.setFillColor(color(0x1E5E2C)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(bgPath); ctx.clip()
    let bg = CGGradient(colorsSpace: space, colors: [color(0x3C8F45), color(0x174A22)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // halo lumineux derrière la tranche
    let halo = CGGradient(colorsSpace: space, colors: [color(0xFFF2A8, 0.35), color(0xFFF2A8, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(halo, startCenter: CGPoint(x: 500, y: 520), startRadius: 0, endCenter: CGPoint(x: 500, y: 520), endRadius: 420, options: [])
    ctx.restoreGState()

    let c = CGPoint(x: 500, y: 492)
    let R: CGFloat = 292

    // Écorce
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 26, color: color(0x0B2410, 0.55))
    ctx.addEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R))
    ctx.setFillColor(color(0xF4BE00)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R)); ctx.clip()
    let rind = CGGradient(colorsSpace: space, colors: [color(0xFFE25A), color(0xF0B000)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(rind, start: CGPoint(x: c.x, y: c.y + R), end: CGPoint(x: c.x, y: c.y - R), options: [])
    ctx.restoreGState()

    // Ziste (blanc)
    let pithR = R * 0.9
    ctx.addEllipse(in: CGRect(x: c.x - pithR, y: c.y - pithR, width: 2 * pithR, height: 2 * pithR))
    ctx.setFillColor(color(0xFFF7D6)); ctx.fillPath()

    // Quartiers
    let segments = 10
    let rOut = R * 0.82, rIn = R * 0.1
    let wedges = CGMutablePath()
    for i in 0..<segments {
        let a0 = CGFloat.pi / 2 - CGFloat(i) * 2 * .pi / CGFloat(segments)
        let a1 = a0 - 2 * .pi / CGFloat(segments)
        let p = CGMutablePath()
        p.addArc(center: c, radius: rOut, startAngle: a0, endAngle: a1, clockwise: true)
        p.addArc(center: c, radius: rIn, startAngle: a1, endAngle: a0, clockwise: false)
        p.closeSubpath()
        wedges.addPath(p)
    }
    ctx.saveGState()
    ctx.addPath(wedges); ctx.clip()
    let pulp = CGGradient(colorsSpace: space, colors: [color(0xFFF6B0), color(0xFFDD3C), color(0xF9CB16)] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawRadialGradient(pulp, startCenter: c, startRadius: 0, endCenter: c, endRadius: rOut, options: [])
    ctx.restoreGState()
    // Séparateurs arrondis entre quartiers
    ctx.addPath(wedges)
    ctx.setStrokeColor(color(0xFFF7D6)); ctx.setLineWidth(20); ctx.setLineJoin(.round); ctx.strokePath()
    // Cœur
    ctx.addEllipse(in: CGRect(x: c.x - 22, y: c.y - 22, width: 44, height: 44))
    ctx.setFillColor(color(0xFFF7D6)); ctx.fillPath()

    // Reflet
    ctx.saveGState()
    let gloss = CGMutablePath()
    gloss.addArc(center: c, radius: R * 0.97, startAngle: .pi * 0.62, endAngle: .pi * 0.9, clockwise: false)
    ctx.addPath(gloss)
    ctx.setStrokeColor(color(0xFFFFFF, 0.55)); ctx.setLineWidth(12); ctx.setLineCap(.round); ctx.strokePath()
    ctx.restoreGState()

    // Feuille
    ctx.saveGState()
    ctx.translateBy(x: c.x + R * 0.78, y: c.y + R * 0.8)
    ctx.rotate(by: -0.6)
    let leaf = CGMutablePath()
    leaf.move(to: CGPoint(x: -90, y: 0))
    leaf.addQuadCurve(to: CGPoint(x: 110, y: 0), control: CGPoint(x: 10, y: 88))
    leaf.addQuadCurve(to: CGPoint(x: -90, y: 0), control: CGPoint(x: 10, y: -88))
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: color(0x0B2410, 0.5))
    ctx.addPath(leaf); ctx.setFillColor(color(0x8FD16E)); ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.addPath(leaf); ctx.clip()
    let leafG = CGGradient(colorsSpace: space, colors: [color(0xA9E07F), color(0x5FAE48)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(leafG, start: CGPoint(x: 0, y: 60), end: CGPoint(x: 0, y: -60), options: [])
    ctx.move(to: CGPoint(x: -80, y: 0)); ctx.addLine(to: CGPoint(x: 100, y: 0))
    ctx.setStrokeColor(color(0x3E8A33, 0.8)); ctx.setLineWidth(7); ctx.setLineCap(.round); ctx.strokePath()
    ctx.restoreGState()
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let specs: [(Int, Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
var images: [String] = []
for (pt, scale) in specs {
    let px = pt * scale
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    drawIcon(ctx, size: CGFloat(px))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
    images.append(#"{ "idiom" : "mac", "size" : "\#(pt)x\#(pt)", "scale" : "\#(scale)x", "filename" : "\#(name)" }"#)
}
let json = "{\n  \"images\" : [\n    " + images.joined(separator: ",\n    ") + "\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
try! json.write(toFile: out + "/Contents.json", atomically: true, encoding: .utf8)
print("Icône générée dans \(out)")
