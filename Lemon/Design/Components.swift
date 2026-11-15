import SwiftUI

// MARK: - Conteneurs

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Citrus.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Citrus.line, lineWidth: 1))
    }
}

/// Bandeau d'en-tête : dégradé pulpe avec une tranche géante en filigrane.
struct HeroPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    LinearGradient(colors: [Citrus.heroTop, Citrus.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                    WedgesShape(segments: 10, progress: 1)
                        .fill(Citrus.lemon.opacity(0.16))
                        .frame(width: 320, height: 320)
                        .offset(x: 110, y: -130)
                    WedgesShape(segments: 10, progress: 1)
                        .stroke(Citrus.heroTop, lineWidth: 6)
                        .frame(width: 320, height: 320)
                        .offset(x: 110, y: -130)
                }
                // Le clipShape ne rogne que le dessin : sans ça, les quartiers décalés captent les clics au-dessus du panneau.
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Citrus.line, lineWidth: 1))
    }
}

struct ScreenScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .padding(24)
                .frame(maxWidth: 1180)
                .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .background(Citrus.canvas)
    }
}

// MARK: - Boutons

struct ZestButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, danger, quiet }
    var kind: Kind = .primary
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        ZestButtonBody(configuration: configuration, kind: kind, compact: compact)
    }
}

private struct ZestButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: ZestButtonStyle.Kind
    let compact: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.rounded(compact ? 12 : 14, .semibold))
            .lineLimit(1)
            .padding(.horizontal, compact ? 12 : 20)
            .padding(.vertical, compact ? 6 : 10)
            .foregroundStyle(foreground)
            .background(Capsule(style: .continuous).fill(background))
            .overlay(Capsule(style: .continuous).strokeBorder(border, lineWidth: 1))
            .shadow(color: kind == .primary && isEnabled ? Citrus.zest.opacity(0.35) : .clear,
                    radius: configuration.isPressed ? 2 : 8, y: configuration.isPressed ? 1 : 4)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
            .contentShape(Capsule())
    }

    private var foreground: Color {
        switch kind {
        case .primary: Citrus.onLemon
        case .secondary, .quiet: Citrus.ink
        case .danger: .white
        }
    }

    private var background: AnyShapeStyle {
        switch kind {
        case .primary: AnyShapeStyle(LinearGradient(colors: [Citrus.lemon, Citrus.zest], startPoint: .top, endPoint: .bottom))
        case .secondary: AnyShapeStyle(Citrus.card)
        case .quiet: AnyShapeStyle(Color.clear)
        case .danger: AnyShapeStyle(Citrus.bloodOrange)
        }
    }

    private var border: Color {
        switch kind {
        case .primary: Citrus.zest.opacity(0.7)
        case .secondary: Citrus.line
        case .quiet: .clear
        case .danger: Citrus.bloodOrange
        }
    }
}

extension ButtonStyle where Self == ZestButtonStyle {
    static var zest: ZestButtonStyle { ZestButtonStyle(kind: .primary) }
    static var peel: ZestButtonStyle { ZestButtonStyle(kind: .secondary) }
    static func zest(_ kind: ZestButtonStyle.Kind, compact: Bool = false) -> ZestButtonStyle {
        ZestButtonStyle(kind: kind, compact: compact)
    }
}

/// Petit bouton icône rond (actions de ligne).
struct RoundIconButton: View {
    let symbol: String
    var help: String = ""
    var tint: Color = Citrus.inkSoft
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Citrus.cardAlt))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - Cases à cocher

enum CheckState { case on, off, mixed }

struct LemonCheckbox: View {
    var state: CheckState
    var disabled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(state == .off ? Color.clear : Citrus.leaf)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(state == .off ? Citrus.inkFaint : Citrus.leaf, lineWidth: 1.5)
                if state == .on {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                } else if state == .mixed {
                    Capsule().fill(.white).frame(width: 8, height: 2.5)
                }
            }
            .frame(width: 18, height: 18)
            .opacity(disabled ? 0.35 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

// MARK: - Petits éléments

struct IconChip: View {
    let symbol: String
    var tint: Color = Citrus.zest
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(tint.opacity(0.16)))
    }
}

struct Pill: View {
    let text: String
    var tint: Color = Citrus.leaf
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            Text(text).font(.rounded(11, .semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(tint)
        .background(Capsule().fill(tint.opacity(0.14)))
        .fixedSize()
    }
}

/// Barre de remplissage façon « jus ».
struct JuiceBar: View {
    var value: Double
    var tint: Color = Citrus.zest
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Citrus.cardAlt)
                Capsule()
                    .fill(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, geo.size.width * min(max(value, 0), 1)))
                    .opacity(value > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: value)
    }
}

struct SectionLabel: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(text.uppercased())
                .font(.rounded(11, .bold))
                .tracking(0.8)
                .foregroundStyle(Citrus.inkSoft)
            Spacer()
            if let trailing {
                Text(trailing).font(.rounded(11, .medium)).foregroundStyle(Citrus.inkFaint)
            }
        }
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            IconChip(symbol: symbol, tint: Citrus.leaf, size: 48)
            Text(title).font(.rounded(17, .semibold)).foregroundStyle(Citrus.ink)
            Text(message).font(.rounded(13)).foregroundStyle(Citrus.inkSoft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: 360)
        .padding(30)
        .frame(maxWidth: .infinity)
    }
}

/// Bandeau d'avertissement quand l'accès complet au disque manque.
struct PermissionBanner: View {
    var message = "Sans lui, Lemon ne peut pas atteindre la plupart des caches système."
    @State private var dismissed = false

    var body: some View {
        if !dismissed {
            HStack(spacing: 12) {
                IconChip(symbol: "lock.shield", tint: Citrus.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("L'accès complet au disque est désactivé").font(.rounded(13, .semibold)).foregroundStyle(Citrus.ink)
                    Text(message).font(.rounded(12)).foregroundStyle(Citrus.inkSoft)
                }
                Spacer()
                Button("Ouvrir Réglages") { Permissions.openFullDiskAccessSettings() }
                    .buttonStyle(.zest(.secondary, compact: true))
                Button { dismissed = true } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(Citrus.inkFaint)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Citrus.orange.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Citrus.orange.opacity(0.3)))
        }
    }
}

// MARK: - Graphiques

struct SparklineShape: Shape {
    var values: [Double]
    var maxValue: Double? = nil
    var closed = false

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count > 1 else { return p }
        let top = max(maxValue ?? (values.max() ?? 1), 0.0001)
        let step = rect.width / CGFloat(values.count - 1)
        func point(_ i: Int) -> CGPoint {
            CGPoint(x: rect.minX + CGFloat(i) * step,
                    y: rect.maxY - rect.height * CGFloat(min(values[i] / top, 1)))
        }
        p.move(to: point(0))
        for i in 1..<values.count {
            let prev = point(i - 1), cur = point(i)
            let mid = CGPoint(x: (prev.x + cur.x) / 2, y: (prev.y + cur.y) / 2)
            p.addQuadCurve(to: mid, control: CGPoint(x: (prev.x + mid.x) / 2, y: prev.y))
            p.addQuadCurve(to: cur, control: CGPoint(x: (mid.x + cur.x) / 2, y: cur.y))
        }
        if closed {
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        }
        return p
    }
}

struct Sparkline: View {
    var values: [Double]
    var maxValue: Double? = nil
    var tint: Color = Citrus.zest

    var body: some View {
        ZStack {
            SparklineShape(values: values, maxValue: maxValue, closed: true)
                .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            SparklineShape(values: values, maxValue: maxValue)
                .stroke(tint, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
    }
}
