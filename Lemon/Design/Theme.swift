import SwiftUI
import AppKit

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }

    /// Couleur qui suit l'apparence claire / sombre du système.
    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }

    /// Variante lisible d'une teinte pastel, pour le texte et les icônes posés sur un fond de cette teinte.
    /// En clair : plus sombre et un peu plus saturée. En sombre : légèrement éclaircie.
    var deep: Color {
        let base = NSColor(self)
        return Color(nsColor: NSColor(name: nil) { appearance in
            var resolved = base
            appearance.performAsCurrentDrawingAppearance {
                resolved = base.usingColorSpace(.sRGB) ?? base
            }
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            resolved.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark
                ? NSColor(hue: h, saturation: s * 0.8, brightness: min(1, b * 1.08), alpha: a)
                : NSColor(hue: h, saturation: min(1, s * 1.3 + 0.12), brightness: b * 0.58, alpha: a)
        })
    }
}

/// Palette de Lemon : pulpe, écorce, zeste et feuille — en tons pastel, doux et crémeux.
enum Citrus {
    // Marque
    static let lemon = Color.adaptive(0xF8E38C, 0xE6D07C)      // pulpe beurre
    static let zest = Color.adaptive(0xEFCF6B, 0xE0C46A)       // zeste un peu plus soutenu
    static let rind = Color.adaptive(0xEBD27E, 0xC9B466)
    static let pith = Color.adaptive(0xFFFAEA, 0x2E2B22)
    static let leaf = Color.adaptive(0x84B279, 0xA6CB96)       // feuille sauge
    static let leafDeep = Color.adaptive(0x4F7C47, 0xBCDAAE)
    static let onLemon = Color(hex: 0x3A3315)

    // Famille d'agrumes (graphiques, catégories)
    static let lime = Color.adaptive(0xB3D47F, 0xC2DE98)
    static let orange = Color.adaptive(0xF2B386, 0xF0BE96)      // pêche
    static let grapefruit = Color.adaptive(0xEDA3A6, 0xEFB0B1)  // rose pamplemousse
    static let bloodOrange = Color.adaptive(0xE38C7C, 0xEC9E8D) // corail doux
    static let bergamot = Color.adaptive(0x8EC3B2, 0x9DCFBF)    // menthe
    static let yuzu = Color.adaptive(0xE6D97E, 0xE6DC96)
    static let kumquat = Color.adaptive(0xF3C27F, 0xF4CB90)
    static let fingerLime = Color.adaptive(0xBFA9DB, 0xC9B7E2)  // lavande
    static let sky = Color.adaptive(0x9CBFE2, 0xA9C8E7)         // bleu poudré
    static let sand = Color.adaptive(0xCEC4A7, 0x9D957D)

    // Surfaces
    static let canvas = Color.adaptive(0xFBF9F1, 0x1A1915)
    static let card = Color.adaptive(0xFFFEFB, 0x23221D)
    static let cardAlt = Color.adaptive(0xF6F2E3, 0x2C2A24)
    static let heroTop = Color.adaptive(0xFBF1C8, 0x33301F)
    static let heroBottom = Color.adaptive(0xFCF8EA, 0x23221C)
    static let line = Color.adaptive(0xEEE8D6, 0x38352D)

    // Texte
    static let ink = Color.adaptive(0x3A372C, 0xF2EEE1)
    static let inkSoft = Color.adaptive(0x7B7664, 0xACA692)
    static let inkFaint = Color.adaptive(0xAEA994, 0x76715F)
}

extension Font {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

enum Fmt {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, value), countStyle: .file)
    }

    static func memory(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, value), countStyle: .memory)
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        bytes(Int64(bytesPerSecond)) + "/s"
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded())) %"
    }

    static func relative(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: Date())
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "fr_FR")))
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        let d = s / 86_400, h = (s % 86_400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d) j \(h) h" }
        if h > 0 { return "\(h) h \(m) min" }
        return "\(m) min"
    }

    static func plural(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(n) " + (n > 1 ? (plural ?? singular + "s") : singular)
    }
}
