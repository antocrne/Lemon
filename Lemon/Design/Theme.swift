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
}

/// Palette de Lemon : pulpe, écorce, zeste et feuille.
enum Citrus {
    // Marque
    static let lemon = Color(hex: 0xFFD43B)
    static let zest = Color(hex: 0xF5B700)
    static let rind = Color.adaptive(0xEDB600, 0xD9A600)
    static let pith = Color.adaptive(0xFFF7D6, 0x3A3522)
    static let leaf = Color.adaptive(0x3F8F3A, 0x86CF6B)
    static let leafDeep = Color.adaptive(0x24612A, 0x5FAE48)
    static let onLemon = Color(hex: 0x2A2610)

    // Famille d'agrumes (graphiques, catégories)
    static let lime = Color.adaptive(0x7DBA2F, 0xA7DB5C)
    static let orange = Color.adaptive(0xEF8A2B, 0xFFA64D)
    static let grapefruit = Color.adaptive(0xE05A63, 0xFF7B82)
    static let bloodOrange = Color.adaptive(0xC8442F, 0xFF7A5C)
    static let bergamot = Color.adaptive(0x3F8C7A, 0x7CC6B1)
    static let yuzu = Color.adaptive(0xD6C21C, 0xE8DC5A)
    static let kumquat = Color.adaptive(0xF2A33A, 0xFFBE5C)
    static let fingerLime = Color.adaptive(0x8D5BA8, 0xC08FDA)
    static let sky = Color.adaptive(0x4F8FCF, 0x86B9EC)
    static let sand = Color.adaptive(0xB9AC86, 0x8E866B)

    // Surfaces
    static let canvas = Color.adaptive(0xFFFCF0, 0x15140F)
    static let card = Color.adaptive(0xFFFFFF, 0x1F1D16)
    static let cardAlt = Color.adaptive(0xFFF7DC, 0x29261C)
    static let heroTop = Color.adaptive(0xFFF0A6, 0x332E16)
    static let heroBottom = Color.adaptive(0xFFFAE6, 0x1D1B13)
    static let line = Color.adaptive(0xF0E5BC, 0x37332A)

    // Texte
    static let ink = Color.adaptive(0x29271C, 0xF6F1DC)
    static let inkSoft = Color.adaptive(0x6F6A52, 0xAAA48A)
    static let inkFaint = Color.adaptive(0xA9A386, 0x6E6955)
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
